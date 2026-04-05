import SwiftUI
import OneNoteCore

struct ImportProgressView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(spacing: 24) {
            Text("Importing…")
                .font(.title2.bold())

            ProgressView(value: state.importProgress.fractionCompleted)
                .progressViewStyle(.linear)
                .frame(maxWidth: 500)

            HStack(spacing: 4) {
                Text("\(state.importProgress.completedPages)")
                    .fontWeight(.bold)
                Text("of")
                    .foregroundStyle(.secondary)
                Text("\(state.importProgress.totalPages)")
                    .fontWeight(.bold)
                Text("pages")
                    .foregroundStyle(.secondary)
            }
            .font(.title3)

            if !state.currentPageTitle.isEmpty {
                Text("Current: \(state.currentPageTitle)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 500)
            }

            // Live results table
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(state.importProgress.results.enumerated()), id: \.offset) { _, result in
                        ImportResultRow(result: result)
                    }
                }
                .padding(.horizontal)
            }
            .frame(maxWidth: .infinity, maxHeight: 260)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal)
        }
        .padding(32)
    }
}

struct ImportResultRow: View {
    let result: PageImportResult

    var body: some View {
        HStack(spacing: 8) {
            statusIcon
            Text(result.page.title)
                .font(.caption)
                .lineLimit(1)
            Spacer()
            Text(String(format: "%.1fs", result.duration))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch result.status {
        case .succeeded:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .skipped:
            Image(systemName: "arrow.uturn.forward.circle.fill").foregroundStyle(.orange)
        case .failed:
            Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
        case .pending, .inProgress:
            ProgressView().scaleEffect(0.5)
        }
    }
}
