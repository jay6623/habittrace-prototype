import Foundation

struct HealthResponse: Decodable {
    let status: String
    let ready: Bool
    let mlModelsLoaded: Bool
    let aiV2ModelsLoaded: Bool
    let supabaseConfigured: Bool
    let aiSupabaseConfigured: Bool
    let authSupabaseConfigured: Bool
    /// True on backends that honour `read_only` chat turns. Absent on
    /// older deployments, which voice intents treat as unsupported.
    let coachReadOnlySupported: Bool?
}
