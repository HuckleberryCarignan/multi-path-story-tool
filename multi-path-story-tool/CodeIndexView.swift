import SwiftUI
import UniformTypeIdentifiers

// Master index of every distinct, non-blank code used across all Story Entries
// in the document. Lives beside the Story Entry panel so the codes stay handy
// while writing dialogue. Strike-through state is a local scratch aid (not
// part of the saved document) for the user to track which codes they've
// already accounted for.
struct CodeIndexView: View {
    var vm: StoryViewModel
    @Binding var isCollapsed: Bool

    @State private var sortAscending = true
    @State private var crossedOutCodes: Set<String> = []
    @State private var tooltipCode: String?
    @State private var hoverTask: Task<Void, Never>?
    @State private var selectedCode: String?
    @FocusState private var listFocused: Bool

    var sortedCodes: [(code: String, description: String)] {
        var descriptionsByCode: [String: String] = [:]
        for entryCode in vm.nodes.flatMap({ $0.codes }) {
            let code = entryCode.code.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !code.isEmpty else { continue }
            let description = entryCode.description.trimmingCharacters(in: .whitespacesAndNewlines)
            if descriptionsByCode[code] == nil || descriptionsByCode[code]?.isEmpty == true {
                descriptionsByCode[code] = description
            }
        }
        let entries = descriptionsByCode.map { (code: $0.key, description: $0.value) }
        return sortAscending
            ? entries.sorted { $0.code < $1.code }
            : entries.sorted { $0.code > $1.code }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isCollapsed {
                collapsedHeader
            } else {
                expandedHeader

                Divider()

                if sortedCodes.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(sortedCodes, id: \.code) { entry in
                                codeRow(entry)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
        .background(Color(nsColor: .controlBackgroundColor))
        // Focusable so ⌘C / ⌘X / ⌘V work here once a row has been clicked. The list
        // is derived from the entries, so Cut behaves as Copy, and Paste adds a new
        // code to the selected Story Entry.
        .focusable(!isCollapsed)
        .focused($listFocused)
        .focusEffectDisabled()
        .onCopyCommand { copyProviders() }
        .onCutCommand { copyProviders() }
        .onPasteCommand(of: [.plainText]) { _ in pasteCode() }
        .contextMenu {
            if !isCollapsed {
                Button("Paste Code to Selected Entry") { pasteCode() }
                    .disabled(!canPaste)
            }
        }
    }

    // MARK: - Copy / paste

    private func clipboardText(for entry: (code: String, description: String)) -> String {
        entry.description.isEmpty ? entry.code : "\(entry.code) - \(entry.description)"
    }

    private func copy(_ entry: (code: String, description: String)) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(clipboardText(for: entry), forType: .string)
    }

    private func copyProviders() -> [NSItemProvider] {
        guard let code = selectedCode,
              let entry = sortedCodes.first(where: { $0.code == code }) else { return [] }
        return [NSItemProvider(object: clipboardText(for: entry) as NSString)]
    }

    private var canPaste: Bool {
        guard let id = vm.selectedNodeID,
              let node = vm.nodes.first(where: { $0.id == id }) else { return false }
        return node.codes.count < vm.maxEntryCodes
            && NSPasteboard.general.string(forType: .string) != nil
    }

    // Accepts "CODE" or "CODE - description" (the format Copy produces).
    private func pasteCode() {
        guard let id = vm.selectedNodeID,
              let text = NSPasteboard.general.string(forType: .string)?
                  .trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else { NSSound.beep(); return }
        let firstLine = text.components(separatedBy: .newlines).first ?? text
        let parts = firstLine.components(separatedBy: " - ")
        let code = parts[0]
        let description = parts.dropFirst().joined(separator: " - ")
            .trimmingCharacters(in: .whitespaces)
        if !vm.addCode(to: id, code: code, description: description) { NSSound.beep() }
    }

    private var expandedHeader: some View {
        HStack {
            Button {
                isCollapsed = true
            } label: {
                Image(systemName: "chevron.left")
            }
            .buttonStyle(.borderless)
            .help("Collapse Code Word List")

            Text("Code Word List")
                .font(.headline)
            Spacer()
            Button {
                sortAscending.toggle()
            } label: {
                Image(systemName: sortAscending ? "arrow.up" : "arrow.down")
            }
            .buttonStyle(.borderless)
            .help(sortAscending ? "Sorted A to Z — click for Z to A" : "Sorted Z to A — click for A to Z")
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: panelHeaderHeight, maxHeight: panelHeaderHeight, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var collapsedHeader: some View {
        VStack(alignment: .leading, spacing: 50) {
            Button {
                isCollapsed = false
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 20, weight: .bold))
            }
            .buttonStyle(.borderless)
            .help("Expand Code Word List")

            Text("Code Word List")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.secondary)
                .fixedSize()
                .rotationEffect(.degrees(-90))
                .frame(width: 20, height: 130)
        }
        .padding(.top, 14)
        .padding(.leading, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    func truncatedDescription(_ description: String) -> String {
        guard description.count > 15 else { return description }
        return description.prefix(15) + "..."
    }

    private func codeRow(_ entry: (code: String, description: String)) -> some View {
        let isCrossedOut = crossedOutCodes.contains(entry.code)
        return HStack(spacing: 0) {
            Text(entry.code)
                .font(.system(.body, design: .monospaced))
            if !entry.description.isEmpty {
                Text(" - \(truncatedDescription(entry.description))")
                    .font(.body)
            }
        }
        .strikethrough(isCrossedOut)
        .foregroundStyle(isCrossedOut ? .secondary : .primary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .background(selectedCode == entry.code ? Color.accentColor.opacity(0.15) : Color.clear)
        .contentShape(Rectangle())
        .contextMenu {
            Button("Copy") { copy(entry) }
            Button("Cut") { copy(entry) }
            Button("Paste Code to Selected Entry") { pasteCode() }
                .disabled(!canPaste)
        }
        .onTapGesture {
            selectedCode = entry.code
            listFocused = true
            if isCrossedOut { crossedOutCodes.remove(entry.code) } else { crossedOutCodes.insert(entry.code) }
        }
        .onHover { hovering in
            hoverTask?.cancel()
            if hovering && !entry.description.isEmpty {
                hoverTask = Task {
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    if !Task.isCancelled {
                        tooltipCode = entry.code
                    }
                }
            } else {
                tooltipCode = nil
            }
        }
        .popover(isPresented: Binding(
            get: { tooltipCode == entry.code },
            set: { isPresented in if !isPresented { tooltipCode = nil } }
        )) {
            Text(entry.description)
                .padding()
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "number")
                .font(.system(size: 28))
                .foregroundStyle(.tertiary)
            Text("No codes yet")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
