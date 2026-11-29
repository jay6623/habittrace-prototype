"""Read-only coach turns: tool filtering, refused writes, no planning fallbacks.

Voice clients send ``read_only: true``. The guarantee lives in the tool registry
and the stream, not in prompt wording, so these tests drive the registry and
``ChatService.stream`` directly with LLM fakes that request writes anyway.
"""

from __future__ import annotations

import asyncio
import json

from fastapi.testclient import TestClient

from app.schemas.chat import ChatRequest
from app.schemas.coach_tools import ToolCall, ToolDecision
from app.services import chat_service as chat_service_module
from app.services.chat_service import SCOPE_REDIRECT, ChatService
from app.services.coach_tool_registry import READ_ONLY_TOOL_ERROR, CoachToolRegistry
from app.services.coaching_context_service import CoachingContextService
from app.services.coaching_planning_service import CoachingPlanningService
from app.services.coaching_recommendation_service import CoachingRecommendationService
from tests.test_coach_tools import (
    _event_payloads,
    _NeverReadContext,
    _PlanningContext,
    _PlanningLLM,
    _PreferenceDB,
    _ProposalRepository,
    _ReadOnlyDB,
    _ToolSelectingLLM,
)

READ_TOOLS = {
    "get_task_performance",
    "get_failure_patterns",
    "get_schedule",
    "get_user_preferences",
}
WRITE_TOOLS = {"find_available_times", "generate_daily_schedule", "save_user_preferences"}


def _collect(service: ChatService, message: str) -> list[str]:
    async def run() -> list[str]:
        return [event async for event in service.stream("trusted-user", message, [])]

    return asyncio.run(run())


# ── Registry ────────────────────────────────────────────────────────────────


def test_read_only_registry_advertises_only_read_tools() -> None:
    registry = CoachToolRegistry(_NeverReadContext(), read_only=True)

    definitions = registry.definitions()

    assert {tool.name for tool in definitions} == READ_TOOLS
    assert all(tool.kind == "read" for tool in definitions)
    # Default mode is untouched: the PWA still sees every tool.
    assert len(CoachToolRegistry(_NeverReadContext()).definitions()) == 7


def test_read_only_registry_refuses_writes_before_touching_data() -> None:
    db = _PreferenceDB()
    registry = CoachToolRegistry(CoachingContextService(db), read_only=True)

    results = registry.execute_many(
        [
            ToolCall(
                name="save_user_preferences",
                arguments={"minimum_buffer_minutes": 15, "preferred_day_start": "09:00"},
            ),
            ToolCall(
                name="find_available_times",
                arguments={"mode": "create_task_proposal", "title": "Study"},
            ),
            ToolCall(name="find_available_times", arguments={"mode": "suggest_times"}),
            ToolCall(name="generate_daily_schedule", arguments={"tasks": []}),
        ],
        user_id="trusted-user",
        timezone_name="UTC",
    )

    assert [result.ok for result in results] == [False, False, False, False]
    assert {result.error for result in results} == {READ_ONLY_TOOL_ERROR}
    assert all(result.proposal is None for result in results)
    assert db.writes == [], "the mutation handler was never reached"


def test_read_only_registry_still_executes_read_tools() -> None:
    db = _ReadOnlyDB({"tasks": [], "executions": [], "user_coaching_preferences": []})
    registry = CoachToolRegistry(CoachingContextService(db), read_only=True)

    result = registry.execute(
        ToolCall(name="get_user_preferences", arguments={}),
        user_id="trusted-user",
        timezone_name="UTC",
    )

    assert result.ok is True
    assert result.error is None


# ── Stream ──────────────────────────────────────────────────────────────────


def test_read_only_stream_acknowledges_mode_and_refuses_a_requested_write() -> None:
    db = _PreferenceDB()
    service = ChatService(None, read_only=True)
    service.tool_registry = CoachToolRegistry(CoachingContextService(db), read_only=True)
    llm = _ToolSelectingLLM(
        ToolDecision(
            calls=[
                ToolCall(
                    name="save_user_preferences",
                    arguments={"preferred_day_start": "08:00"},
                )
            ]
        )
    )
    service.llm = llm

    events = _collect(service, "Set my day start to 8 AM")
    payloads = _event_payloads(events)

    assert payloads[0] == {"mode": "read_only"}, "the first frame acknowledges the mode"
    assert {tool.name for tool in llm.tools} == READ_TOOLS, "write tools were never offered"
    assert any("token" in payload for payload in payloads)
    assert not any("proposal" in payload for payload in payloads)
    assert READ_ONLY_TOOL_ERROR in llm.final_messages[0]["content"]
    assert db.writes == []
    assert events[-1] == "data: [DONE]\n\n"


def test_read_only_skips_the_proposal_fallback_when_selection_fails() -> None:
    message = "Schedule a study session on 2026-09-03 at 7 PM for 2 hours"

    def make_service(read_only: bool) -> tuple[ChatService, _ProposalRepository]:
        repository = _ProposalRepository()
        context = _PlanningContext()
        service = ChatService(None, read_only=read_only)
        service.context_service = context
        service.repository = repository
        service.recommender = CoachingRecommendationService()
        service.planning_service = CoachingPlanningService(
            context, CoachingRecommendationService(), repository
        )
        service.tool_registry = CoachToolRegistry(
            context, service.planning_service, read_only=read_only
        )
        service.llm = _PlanningLLM()
        service._open_conversation = lambda _user, _conversation: (None, [])
        return service, repository

    # Control: with tool selection unavailable, the default mode still falls
    # back to deterministic planning and creates a pending proposal.
    default_service, default_repository = make_service(read_only=False)
    default_payloads = _event_payloads(_collect(default_service, message))
    assert default_repository.proposals, "default behaviour unchanged"
    assert any("proposal" in payload for payload in default_payloads)

    # Read-only: the same failure path redirects instead of writing anything.
    service, repository = make_service(read_only=True)
    events = _collect(service, message)
    payloads = _event_payloads(events)

    assert payloads == [{"mode": "read_only"}, {"token": SCOPE_REDIRECT}]
    assert repository.proposals == []
    assert events[-1] == "data: [DONE]\n\n"


def test_default_mode_emits_no_acknowledgement_and_keeps_every_tool() -> None:
    service = ChatService(None)
    service.tool_registry = CoachToolRegistry(_NeverReadContext())
    llm = _ToolSelectingLLM(ToolDecision())
    service.llm = llm

    payloads = _event_payloads(_collect(service, "Hey, good to see you!"))

    assert service.read_only is False
    assert payloads == [{"token": "A compatible streamed response."}]
    assert {tool.name for tool in llm.tools} == READ_TOOLS | WRITE_TOOLS


# ── Contract ────────────────────────────────────────────────────────────────


def test_chat_request_read_only_defaults_to_false() -> None:
    assert ChatRequest(message="hello").read_only is False
    assert ChatRequest.model_validate({"message": "hello", "read_only": True}).read_only is True


def test_health_advertises_read_only_support(client: TestClient) -> None:
    body = client.get("/health").json()

    assert body["coach_read_only_supported"] is True


def test_chat_route_passes_read_only_through_to_the_stream(
    authenticated_client: TestClient, monkeypatch
) -> None:
    monkeypatch.setattr(
        chat_service_module, "get_llm_client", lambda: _ToolSelectingLLM(ToolDecision())
    )

    read_only = authenticated_client.post(
        "/chat", json={"message": "How was my week?", "read_only": True}
    )
    frames = [
        json.loads(line.removeprefix("data: "))
        for line in read_only.text.splitlines()
        if line.startswith("data: {")
    ]
    assert read_only.status_code == 200
    assert frames[0] == {"mode": "read_only"}

    default = authenticated_client.post("/chat", json={"message": "How was my week?"})
    default_frames = [
        json.loads(line.removeprefix("data: "))
        for line in default.text.splitlines()
        if line.startswith("data: {")
    ]
    assert default.status_code == 200
    assert {"mode": "read_only"} not in default_frames
