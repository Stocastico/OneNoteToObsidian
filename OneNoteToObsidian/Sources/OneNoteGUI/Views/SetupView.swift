import SwiftUI
import OneNoteCore

/// Combined notebook picker + vault picker + settings before import starts.
struct SetupView: View {
    @EnvironmentObject var state: AppState
    @State private var showFilePicker = false

    var body: some View {
        HSplitView {
            // Left: notebook picker
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Notebooks")
                        .font(.headline)
                        .padding()
                    Spacer()
                    if state.isLoadingNotebooks {
                        ProgressView().scaleEffect(0.6).padding()
                    } else {
                        Button {
                            Task { await state.loadNotebooks() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.plain)
                        .padding()
                    }
                }
                Divider()
                NotebookPickerView()
                Spacer()
                HStack {
                    Button("Select All") {
                        state.selectedNotebookIDs = Set(state.notebooks.map(\.notebook.id))
                    }
                    Button("Select None") {
                        state.selectedNotebookIDs = []
                    }
                }
                .padding()
            }
            .frame(minWidth: 220, maxWidth: 280)

            // Right: config + start
            VStack(alignment: .leading, spacing: 20) {
                Text("Import Settings")
                    .font(.title2.bold())
                    .padding(.top)

                // Vault path
                GroupBox("Obsidian Vault") {
                    HStack {
                        Text(state.vaultURL?.lastPathComponent ?? "Not selected")
                            .foregroundStyle(state.vaultURL == nil ? .secondary : .primary)
                            .lineLimit(1)
                        Spacer()
                        Button("Choose…") {
                            showFilePicker = true
                        }
                    }
                    .padding(4)
                }

                // Options
                GroupBox("Options") {
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle("Download images locally", isOn: $state.downloadImages)
                        Toggle("Rewrite OneNote links to [[wikilinks]]", isOn: $state.resolveInternalLinks)
                        Toggle("Add YAML frontmatter", isOn: $state.addFrontmatter)
                        Toggle("Skip already-imported pages", isOn: $state.skipExisting)

                        HStack {
                            Text("Import subfolder")
                            TextField("(vault root)", text: $state.importSubfolder)
                                .textFieldStyle(.roundedBorder)
                        }

                        HStack {
                            Text("Max concurrency")
                            Stepper("\(state.maxConcurrency)", value: $state.maxConcurrency, in: 1...16)
                        }
                    }
                    .padding(4)
                }

                Spacer()

                HStack {
                    Button("Sign Out") {
                        Task { await state.signOut() }
                    }
                    .foregroundStyle(.secondary)

                    Spacer()

                    Button {
                        Task { await state.startImport() }
                    } label: {
                        Label("Start Import", systemImage: "arrow.down.circle.fill")
                    }
                    .controlSize(.large)
                    .buttonStyle(.borderedProminent)
                    .disabled(!canStartImport)
                }
            }
            .padding()
            .frame(minWidth: 380)
        }
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if let url = try? result.get().first {
                state.vaultURL = url
            }
        }
        .task { if state.notebooks.isEmpty { await state.loadNotebooks() } }
    }

    private var canStartImport: Bool {
        state.vaultURL != nil && !state.notebooks.isEmpty
    }
}
