import SwiftUI

struct LoginView: View {
    @EnvironmentObject var state: AppState
    @State private var clientID = ""
    @Environment(\.hostingWindow) private var window

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "note.text")
                .font(.system(size: 64))
                .foregroundStyle(.blue)

            Text("OneNote to Obsidian")
                .font(.largeTitle.bold())

            Text("Import your OneNote notebooks into an Obsidian vault.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            VStack(alignment: .leading, spacing: 8) {
                Text("Azure AD Client ID")
                    .font(.headline)
                TextField("xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx", text: $clientID)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 360)
                Text("Register a free app at portal.azure.com to get a Client ID.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let error = state.authError {
                Text(error)
                    .foregroundStyle(.red)
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            Button {
                state.setup(clientID: clientID)
                Task { await state.signIn(presentationAnchor: window) }
            } label: {
                Label("Sign in with Microsoft", systemImage: "person.circle.fill")
                    .frame(width: 280)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            .disabled(clientID.isEmpty)
        }
        .padding(40)
        .onAppear {
            // Pre-fill from environment if available
            if let envID = ProcessInfo.processInfo.environment["ONENOTE_CLIENT_ID"] {
                clientID = envID
            }
        }
    }
}
