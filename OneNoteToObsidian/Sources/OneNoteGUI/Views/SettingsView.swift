import SwiftUI
import OneNoteCore

struct SettingsView: View {
    @EnvironmentObject var state: AppState
    @AppStorage("attachmentsFolderName") private var attachmentsFolderName = "_attachments"

    var body: some View {
        Form {
            Section("Authentication") {
                if state.isAuthenticated {
                    HStack {
                        Label("Signed in", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Spacer()
                        Button("Sign Out") {
                            Task { await state.signOut() }
                        }
                        .foregroundStyle(.red)
                    }
                } else {
                    Text("Not signed in").foregroundStyle(.secondary)
                }
            }

            Section("Defaults") {
                HStack {
                    Text("Attachments folder name")
                    Spacer()
                    TextField("_attachments", text: $attachmentsFolderName)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 160)
                }
            }

            Section("About") {
                HStack {
                    Text("Version")
                    Spacer()
                    Text("1.0.0").foregroundStyle(.secondary)
                }
                HStack {
                    Text("Source")
                    Spacer()
                    Link("GitHub", destination: URL(string: "https://github.com/stocastico/experiments")!)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420, height: 300)
        .padding()
    }
}
