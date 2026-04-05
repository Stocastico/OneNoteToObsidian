import SwiftUI
import OneNoteCore

struct NotebookPickerView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(state.notebooks, id: \.notebook.id) { tree in
                    NotebookRowView(tree: tree)
                }
            }
            .padding(.vertical, 8)
        }
    }
}

struct NotebookRowView: View {
    @EnvironmentObject var state: AppState
    let tree: NotebookTree
    @State private var isExpanded = false

    var isSelected: Bool { state.selectedNotebookIDs.contains(tree.notebook.id) }
    var pageCount: Int { countPages(in: tree) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Button {
                    isExpanded.toggle()
                } label: {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .foregroundStyle(.secondary)
                        .frame(width: 14)
                }
                .buttonStyle(.plain)

                Toggle(isOn: Binding(
                    get: { isSelected },
                    set: { on in
                        if on { state.selectedNotebookIDs.insert(tree.notebook.id) }
                        else  { state.selectedNotebookIDs.remove(tree.notebook.id) }
                    }
                )) {
                    HStack(spacing: 6) {
                        Image(systemName: "book.closed.fill")
                            .foregroundStyle(.orange)
                        Text(tree.notebook.displayName)
                        Spacer()
                        Text("\(pageCount) pages")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)

            if isExpanded {
                SectionHierarchyView(sections: tree.sections, groups: tree.sectionGroups, depth: 1)
            }
        }
    }

    private func countPages(in tree: NotebookTree) -> Int {
        tree.sections.reduce(0) { $0 + $1.pages.count } +
        tree.sectionGroups.reduce(0) { countGroupPages($1) + $0 }
    }

    private func countGroupPages(_ node: SectionGroupNode) -> Int {
        node.sections.reduce(0) { $0 + $1.pages.count } +
        node.childGroups.reduce(0) { countGroupPages($1) + $0 }
    }
}

struct SectionHierarchyView: View {
    let sections: [SectionNode]
    let groups: [SectionGroupNode]
    let depth: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(sections, id: \.section.id) { node in
                HStack(spacing: 4) {
                    Image(systemName: "doc.text")
                        .foregroundStyle(.blue)
                        .font(.caption)
                    Text(node.section.displayName)
                    Spacer()
                    Text("\(node.pages.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.leading, CGFloat(depth * 20))
                .padding(.vertical, 3)
            }
            ForEach(groups, id: \.sectionGroup.id) { node in
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 4) {
                        Image(systemName: "folder.fill")
                            .foregroundStyle(.yellow)
                            .font(.caption)
                        Text(node.sectionGroup.displayName)
                            .fontWeight(.medium)
                    }
                    .padding(.leading, CGFloat(depth * 20))
                    .padding(.vertical, 3)

                    SectionHierarchyView(sections: node.sections, groups: node.childGroups, depth: depth + 1)
                }
            }
        }
    }
}
