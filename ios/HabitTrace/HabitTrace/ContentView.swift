import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var taskService: TaskService

    @State private var showingPasswordReset = false

    var body: some View {
        Group {
            if authManager.isLoading {
                ProgressView("Loading HabitTrace...")
            } else if authManager.isAuthenticated {
                MainTabView()
            } else {
                AuthFlowView()
            }
        }
        // The shared services outlive sign-in and sign-out. Clear them
        // whenever the account changes so one user's data never appears
        // under another: tasks are reloaded from the server, and on-device
        // smart routines are switched to the new user's own storage.
        .onChange(of: authManager.currentUserID) { previous, current in
            if previous != current {
                taskService.reset()
                SmartRoutineStore.shared.switchUser(current)
            }
        }
        .task {
            // Also on launch with an existing session, which fires no change.
            SmartRoutineStore.shared.switchUser(authManager.currentUserID)
        }
        // OAuth and password-recovery links return through the app's URL
        // scheme; Supabase exchanges them for a session here.
        .onOpenURL { url in
            Task {
                await handle(url)
            }
        }
        .sheet(isPresented: $showingPasswordReset) {
            ResetPasswordView()
        }
    }

    private func handle(_ url: URL) async {
        do {
            if try await authManager.handleDeepLink(url) == .passwordRecovery {
                showingPasswordReset = true
            }
        } catch {
            authManager.errorMessage = error.localizedDescription
        }
    }
}
