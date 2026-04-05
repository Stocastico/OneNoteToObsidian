import SwiftUI
import OneNoteCore

struct ContentView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        Group {
            if !state.isAuthenticated {
                LoginView()
            } else if state.isImporting {
                ImportProgressView()
            } else if state.importFinished {
                ResultsView()
            } else {
                SetupView()
            }
        }
        .frame(minWidth: 640, minHeight: 480)
    }
}
