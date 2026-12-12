import SwiftUI

struct StoryNodeView: View {
    let node: StoryNode
    var vm: StoryViewModel

    @State private var isEditingName = false
    @State private var editingText = ""
    @FocusState private var nameFieldFocused: Bool
    @AppStorage("appearanceMode") private var appearanceMode: String = "dark"

    private var isSelected:    Bool { vm.selectedNodeIDs.contains(node.id) }
    private var isSource:      Bool { vm.connectingFromNodeID == node.id }
    private var isTarget:      Bool { vm.connectingFromNodeID != nil && !isSource }
    private var isStartEntry:  Bool { vm.startNodeID == node.id }

    private var textAlignment: TextAlignment { .center }
    private var stackAlignment: HorizontalAlignment { .center }
    private var showsCodeBadge: Bool { vm.showCanvasCodeBadge && !node.codes.isEmpty }

    var body: some View {
        VStack(alignment: stackAlignment, spacing: 3) {
            if vm.showCanvasIdentifier {
                Text(node.shortID)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            if isEditingName {
                TextField("Name", text: $editingText)
                    .font(.system(size: 13, weight: .semibold))
                    .multilineTextAlignment(textAlignment)
                    .textFieldStyle(.plain)
                    .focused($nameFieldFocused)
                    .onSubmit { commitEdit() }
                    .onChange(of: nameFieldFocused) { _, focused in
                        if !focused { commitEdit() }
                    }
            } else {
                Text(node.name)
                    .font(.system(size: 13, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(textAlignment)
            }
        }
        // Extra leading padding when the code badge is shown, so its ~20%
        // overlap onto this edge never sits on top of the title/identifier text.
        .padding(.leading, showsCodeBadge ? 10 + codeBadgeOverlap : 10)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .frame(minWidth: nodeWidth, maxWidth: nodeWidth, minHeight: cardMinHeight)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(cardBackground)
                .shadow(color: .black.opacity(0.12), radius: 5, x: 0, y: 2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isEditingName ? Color.accentColor : borderColor,
                        lineWidth: isEditingName ? 2.5 : borderWidth)
        )
        .overlay(alignment: .topLeading) {
            if isStartEntry {
                Image(systemName: "1.circle.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.green)
                    .offset(x: -6, y: -6)
                    .shadow(color: .black.opacity(0.2), radius: 2, x: 0, y: 1)
            }
        }
        .overlay(alignment: .leading) {
            if showsCodeBadge {
                codeBadge
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            guard vm.connectingFromNodeID == nil else { return }
            startEditing()
        }
        .onTapGesture(count: 1) {
            NSLog("DEBUG_TAP fired for %@", node.name)
            if let fromID = vm.connectingFromNodeID, fromID != node.id {
                vm.addConnection(from: fromID, to: node.id)
                vm.connectingFromNodeID = nil
            } else if NSEvent.modifierFlags.contains(.shift) {
                vm.toggleSelection(node.id)
            } else if vm.selectedNodeIDs.count > 1 && vm.selectedNodeIDs.contains(node.id) {
                // Clicking a member of a multi-selection (e.g. a click with a hair of
                // mouse wobble while grabbing the group) must not collapse the box
                // selection down to this one entry; click empty canvas to deselect.
                vm.selectedNodeID = node.id
                vm.selectedConnectionID = nil
            } else {
                vm.selectedNodeID  = node.id
                vm.selectedNodeIDs = [node.id]
                vm.selectedConnectionID = nil
            }
        }
        .contextMenu {
            if !isEditingName { contextMenuContent }
        }
        .onChange(of: isEditingName) { _, editing in
            if editing { nameFieldFocused = true }
        }
    }

    private func startEditing() {
        editingText = node.name
        isEditingName = true
    }

    private func commitEdit() {
        let trimmed = editingText.trimmingCharacters(in: .whitespacesAndNewlines)
        vm.updateNodeName(node.id, trimmed.isEmpty ? node.name : trimmed)
        isEditingName = false
    }

    private var cardBackground: Color {
        if isSource { return Color.orange.opacity(0.18) }
        if isTarget { return Color.accentColor.opacity(0.08) }
        return appearanceMode == "color"
            ? Color.white
            : Color(nsColor: .controlBackgroundColor)
    }

    private var borderColor: Color {
        if isSource   { return .orange }
        if isSelected { return .accentColor }
        if isTarget   { return .accentColor.opacity(0.4) }
        return appearanceMode == "color"
            ? Color(red: 0.68, green: 0.58, blue: 0.90).opacity(0.55)
            : Color(nsColor: .separatorColor)
    }

    private var borderWidth: CGFloat { isSelected || isSource ? 2.5 : 1 }

    // Width sized for 4 monospaced characters plus horizontal padding.
    private var codeBadgeWidth: CGFloat { 38 }

    // How much of the badge overlaps onto the entry box's leading edge — the
    // rest sticks out past it like a tab. Shared with the leading-padding
    // calculation above so the title text is never drawn under that overlap.
    private var codeBadgeOverlap: CGFloat { codeBadgeWidth * 0.2 }

    // Each code row's rendered height, derived from the original tuning
    // (nodeHeight - 12 fit exactly 3 rows) plus a small safety buffer.
    private var codeRowHeight: CGFloat { (nodeHeight - 12) / 3 + 2 }

    // How tall the side badge needs to be for however many codes this entry
    // has — used both to size the badge and, via cardMinHeight below, to keep
    // the entry box itself taller than the badge no matter how many codes it holds.
    private var codeBadgeHeight: CGFloat {
        max(nodeHeight - 12, codeRowHeight * CGFloat(node.codes.count))
    }

    // The entry box must always be larger than its own code-word side badge.
    private var cardMinHeight: CGFloat {
        showsCodeBadge ? codeBadgeHeight + 12 : nodeHeight
    }

    private var codeBadge: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(node.codes) { entry in
                Text(entry.code)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .lineLimit(1)
            }
        }
        .frame(minWidth: codeBadgeWidth, maxWidth: codeBadgeWidth,
               minHeight: codeBadgeHeight, alignment: .topLeading)
        .padding(.horizontal, 4)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(borderColor, lineWidth: borderWidth)
        )
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .offset(x: codeBadgeOverlap - codeBadgeWidth)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var contextMenuContent: some View {
        if let fromID = vm.connectingFromNodeID {
            if fromID == node.id {
                Button("Cancel Connection") {
                    vm.connectingFromNodeID = nil
                }
            } else {
                Button("Connect Here") {
                    vm.addConnection(from: fromID, to: node.id)
                    vm.connectingFromNodeID = nil
                }
            }
        } else {
            Button("Select") {
                vm.selectedNodeID  = node.id
                vm.selectedNodeIDs = [node.id]
            }
            Button("Rename") { startEditing() }
            if isStartEntry {
                Button("Remove as Beginning Entry") { vm.startNodeID = nil }
            } else {
                Button("Set as Beginning Entry") { vm.startNodeID = node.id }
            }
            Button("Connect to\u{2026}") {
                vm.selectedNodeID  = node.id
                vm.selectedNodeIDs = [node.id]
                vm.connectingFromNodeID = node.id
            }
            let outgoing = vm.outgoingConnections(for: node.id)
            if !outgoing.isEmpty {
                Divider()
                ForEach(outgoing, id: \.connection.id) { item in
                    Button("Disconnect \u{2192} \(item.target?.name ?? "deleted node")") {
                        vm.removeConnection(item.connection.id)
                    }
                }
            }
            Divider()
            Button("Delete Story Entry", role: .destructive) {
                vm.deleteNode(node.id)
            }
        }
    }
}

