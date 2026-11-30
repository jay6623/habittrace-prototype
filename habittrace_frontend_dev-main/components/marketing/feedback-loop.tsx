import { loopSteps } from "@/lib/marketing/content";

// Four stops on a circle (top, right, bottom, left) joined by clockwise arcs.
const stops = [
  { cx: 240, cy: 80 },
  { cx: 370, cy: 210 },
  { cx: 240, cy: 340 },
  { cx: 110, cy: 210 },
];

const arcs = [
  "M280.2 86.4A130 130 0 0 1 363.6 169.8",
  "M363.6 250.2A130 130 0 0 1 280.2 333.6",
  "M199.8 333.6A130 130 0 0 1 116.4 250.2",
  "M116.4 169.8A130 130 0 0 1 199.8 86.4",
];

const SLATE = "#94a3b8";
const EMERALD = "#059669";
const labelText = "fill-slate-950 text-[20px] font-semibold";

/** Splits a two-word step title so side labels can wrap onto two lines. */
function twoLines(title: string): [string, string] {
  const [first, ...rest] = title.split(" ");
  return [first, rest.join(" ")];
}

/** The Plan, Track, Understand, Improve cycle drawn as a closed loop. */
export default function FeedbackLoop({
  className = "",
}: {
  className?: string;
}) {
  const [plan, track, understand, improve] = loopSteps;
  const trackLines = twoLines(track.title);
  const improveLines = twoLines(improve.title);

  return (
    <svg
      viewBox="-24 8 528 400"
      className={className}
      role="img"
      aria-label={`The HabitTrace feedback loop: ${loopSteps
        .map((step) => step.title)
        .join(", then ")}, then back to ${plan.title}.`}
    >
      <defs>
        {[SLATE, EMERALD].map((color, index) => (
          <marker
            key={color}
            id={`loop-arrow-${index}`}
            viewBox="0 0 10 10"
            refX="7"
            refY="5"
            markerWidth="7"
            markerHeight="7"
            orient="auto"
          >
            <path
              d="M1 1.5 8 5 1 8.5"
              fill="none"
              stroke={color}
              strokeWidth="1.6"
              strokeLinecap="round"
              strokeLinejoin="round"
            />
          </marker>
        ))}
      </defs>

      {arcs.map((d, index) => {
        // The last arc closes the loop, so it carries the accent color.
        const closing = index === arcs.length - 1;
        return (
          <path
            key={d}
            d={d}
            fill="none"
            stroke={closing ? EMERALD : SLATE}
            strokeWidth="2"
            strokeLinecap="round"
            markerEnd={`url(#loop-arrow-${closing ? 1 : 0})`}
          />
        );
      })}

      {stops.map((stop, index) => (
        <g key={`${stop.cx}-${stop.cy}`}>
          <circle cx={stop.cx} cy={stop.cy} r="24" fill="#0f172a" />
          <text
            x={stop.cx}
            y={stop.cy + 6}
            textAnchor="middle"
            className="fill-white text-[18px] font-semibold"
          >
            {index + 1}
          </text>
        </g>
      ))}

      <text x="240" y="38" textAnchor="middle" className={labelText}>
        {plan.title}
      </text>
      <text y="204" className={labelText}>
        <tspan x="406">{trackLines[0]}</tspan>
        <tspan x="406" dy="22">
          {trackLines[1]}
        </tspan>
      </text>
      <text x="240" y="392" textAnchor="middle" className={labelText}>
        {understand.title}
      </text>
      <text y="204" textAnchor="end" className={labelText}>
        <tspan x="74">{improveLines[0]}</tspan>
        <tspan x="74" dy="22">
          {improveLines[1]}
        </tspan>
      </text>

      <text y="206" textAnchor="middle" className="fill-slate-500 text-[15px]">
        <tspan x="240">Every outcome informs</tspan>
        <tspan x="240" dy="20">
          the next plan
        </tspan>
      </text>
    </svg>
  );
}
