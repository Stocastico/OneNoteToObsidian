import SwiftUI
import OneNoteCore

struct ResultsView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: state.importProgress.failureCount == 0 ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 56))
                .foregroundStyle(state.importProgress.failureCount == 0 ? .green : .orange)

            Text("Import Finished")
                .font(.title.bold())

            HStack(spacing: 32) {
                StatBadge(value: state.importProgress.successCount, label: "Imported", color: .green)
                StatBadge(value: state.importProgress.skippedCount, label: "Skipped", color: .orange)
                StatBadge(value: state.importProgress.failureCount, label: "Failed", color: .red)
            }

            if state.importProgress.failureCount > 0 {
                GroupBox("Failed Pages") {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(failedResults, id: \.page.id) { result in
                                if case .failed(let err) = result.status {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(result.page.title).fontWeight(.medium)
                                        Text(err).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Divider()
                                }
                            }
                        }
                        .padding(8)
                    }
                    .frame(maxHeight: 200)
                }
                .padding(.horizontal, 32)
            }

            HStack(spacing: 16) {
                if let vaultURL = state.vaultURL {
                    Button("Open Vault in Finder") {
                        NSWorkspace.shared.open(vaultURL)
                    }
                }
                Button("Import Again") {
                    state.importFinished = false
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(40)
    }

    private var failedResults: [PageImportResult] {
        state.importProgress.results.filter {
            if case .failed = $0.status { return true }
            return false
        }
    }
}

struct StatBadge: View {
    let value: Int
    let label: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Text("\(value)")
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .foregroundStyle(color)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
