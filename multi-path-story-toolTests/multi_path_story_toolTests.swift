//
//  multi_path_story_toolTests.swift
//  multi-path-story-toolTests
//
//  Created by Christopher Carignan on 8/22/26.
//

import Testing
import Foundation
import CoreGraphics
import SwiftUI
@testable import multi_path_story_tool

// MARK: - StoryNode

@MainActor
@Suite("StoryNode")
struct StoryNodeTests {

    @Test func defaultInitValues() {
        let node = StoryNode()
        #expect(node.name == "New Entry")
        #expect(node.dialogue == "")
        #expect(node.position == .zero)
        #expect(node.width == nodeWidth)
        #expect(node.height == nodeHeight)
    }

    @Test func shortIDIsFirstEightUppercasedCharacters() {
        let id = UUID()
        let node = StoryNode(id: id)
        let expected = String(id.uuidString.prefix(8)).uppercased()
        #expect(node.shortID == expected)
        #expect(node.shortID.count == 8)
    }

    @Test func geometryComputations() {
        let node = StoryNode(position: CGPoint(x: 10, y: 20), width: 100, height: 50)
        #expect(node.topCenter == CGPoint(x: 60, y: 20))
        #expect(node.bottomCenter == CGPoint(x: 60, y: 70))
        #expect(node.rect == CGRect(x: 10, y: 20, width: 100, height: 50))
    }

    @Test func codableRoundTrip() throws {
        let original = StoryNode(name: "Hello", dialogue: "World",
                                  position: CGPoint(x: 5, y: 6), width: 200, height: 80)
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(StoryNode.self, from: data)
        #expect(decoded == original)
    }

    @Test func decodingMissingWidthHeightUsesDefaults() throws {
        let id = UUID()
        let json = """
        {"id":"\(id.uuidString)","name":"Old","dialogue":"","position":[1,2]}
        """
        let decoded = try JSONDecoder().decode(StoryNode.self, from: Data(json.utf8))
        #expect(decoded.width == nodeWidth)
        #expect(decoded.height == nodeHeight)
        #expect(decoded.name == "Old")
    }

    @Test func defaultInitHasNoCodes() {
        let node = StoryNode()
        #expect(node.codes.isEmpty)
    }

    @Test func codableRoundTripPreservesCodes() throws {
        let original = StoryNode(name: "Hello", codes: [
            EntryCode(code: "AB12", description: "Has the key"),
            EntryCode(code: "X", description: "Short one"),
        ])
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(StoryNode.self, from: data)
        #expect(decoded == original)
        #expect(decoded.codes.count == 2)
    }

    @Test func decodingMissingCodesUsesEmptyDefault() throws {
        let id = UUID()
        let json = """
        {"id":"\(id.uuidString)","name":"Old","dialogue":"","position":[1,2]}
        """
        let decoded = try JSONDecoder().decode(StoryNode.self, from: Data(json.utf8))
        #expect(decoded.codes.isEmpty)
    }

    @Test func codableRoundTripPreservesBoldFormatting() throws {
        var text = AttributedString("Bold word")
        let range = text.range(of: "Bold")!
        text[range].inlinePresentationIntent = .stronglyEmphasized

        let original = StoryNode(name: "Styled", dialogue: text)
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(StoryNode.self, from: data)

        #expect(String(decoded.dialogue.characters) == "Bold word")
        let decodedRange = decoded.dialogue.range(of: "Bold")!
        #expect(decoded.dialogue[decodedRange].inlinePresentationIntent == .stronglyEmphasized)
    }

    @Test func decodingLegacyPlainStringDialogueFallsBackToPlainText() throws {
        let id = UUID()
        let json = """
        {"id":"\(id.uuidString)","name":"Old","dialogue":"Legacy plain text","position":[1,2]}
        """
        let decoded = try JSONDecoder().decode(StoryNode.self, from: Data(json.utf8))
        #expect(String(decoded.dialogue.characters) == "Legacy plain text")
    }
}

// MARK: - EntryCode

@MainActor
@Suite("EntryCode")
struct EntryCodeTests {

    @Test func defaultInitValues() {
        let code = EntryCode()
        #expect(code.code == "")
        #expect(code.description == "")
    }

    @Test func codableRoundTrip() throws {
        let original = EntryCode(code: "AB12", description: "Player has the key")
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(EntryCode.self, from: data)
        #expect(decoded == original)
    }
}

// MARK: - StoryGroup

@MainActor
@Suite("StoryGroup")
struct StoryGroupTests {

    @Test func defaultInitValues() {
        let group = StoryGroup(rect: CGRect(x: 0, y: 0, width: 100, height: 100))
        #expect(group.name == "Group")
        #expect(group.colorIndex == 0)
        #expect(group.isPinned == false)
    }

    @Test func codableRoundTrip() throws {
        let original = StoryGroup(name: "Act 1", rect: CGRect(x: 1, y: 2, width: 3, height: 4),
                                   colorIndex: 2, isPinned: true)
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(StoryGroup.self, from: data)
        #expect(decoded == original)
    }

    @Test func decodingMissingIsPinnedDefaultsFalse() throws {
        let id = UUID()
        let json = """
        {"id":"\(id.uuidString)","name":"Old Group","rect":[[0,0],[1,1]],"colorIndex":0}
        """
        let decoded = try JSONDecoder().decode(StoryGroup.self, from: Data(json.utf8))
        #expect(decoded.isPinned == false)
    }
}

// MARK: - NodeConnection

@MainActor
@Suite("NodeConnection")
struct NodeConnectionTests {

    @Test func defaultInitValues() {
        let from = UUID(), to = UUID()
        let conn = NodeConnection(fromNodeID: from, toNodeID: to, colorIndex: 3)
        #expect(conn.fromNodeID == from)
        #expect(conn.toNodeID == to)
        #expect(conn.colorIndex == 3)
        #expect(conn.isOrphaned == false)
        #expect(conn.entryPortOverride == nil)
        #expect(conn.exitPortOverride == nil)
        #expect(conn.code == "")
    }

    @Test func codableRoundTripPreservesCode() throws {
        var original = NodeConnection(fromNodeID: UUID(), toNodeID: UUID())
        original.code = "KEY"
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(NodeConnection.self, from: data)
        #expect(decoded == original)
    }

    @Test func decodingLegacySaveWithoutCodeDefaultsToEmpty() throws {
        let id = UUID(), from = UUID(), to = UUID()
        let json = """
        {"id":"\(id.uuidString)","fromNodeID":"\(from.uuidString)","toNodeID":"\(to.uuidString)","isOrphaned":false,"colorIndex":0}
        """
        let decoded = try JSONDecoder().decode(NodeConnection.self, from: Data(json.utf8))
        #expect(decoded.code == "")
    }
}

// MARK: - StoryViewModel: Node management

@MainActor
@Suite("StoryViewModel node management")
struct StoryViewModelNodeTests {

    @Test func addNodeAppendsAndSelectsIt() {
        let vm = StoryViewModel()
        vm.addNode(at: CGPoint(x: 100, y: 100))
        #expect(vm.nodes.count == 1)
        #expect(vm.selectedNodeID == vm.nodes[0].id)
        #expect(vm.selectedNodeIDs == [vm.nodes[0].id])
    }

    @Test func addNodeAvoidsOverlappingExistingNode() {
        let vm = StoryViewModel()
        vm.addNode(at: CGPoint(x: 0, y: 0))
        vm.addNode(at: CGPoint(x: 0, y: 0))
        #expect(vm.nodes.count == 2)
        #expect(vm.nodes[0].position != vm.nodes[1].position)
        #expect(!vm.nodes[0].rect.intersects(vm.nodes[1].rect))
    }

    @Test func deleteNodeOrphansConnectedEdgesInBothDirections() {
        let vm = StoryViewModel()
        let a = StoryNode(position: CGPoint(x: 0, y: 0))
        let b = StoryNode(position: CGPoint(x: 300, y: 0))
        vm.nodes = [a, b]
        vm.addConnection(from: a.id, to: b.id)
        vm.addConnection(from: b.id, to: a.id)
        vm.startNodeID = a.id
        vm.connectingFromNodeID = a.id

        vm.deleteNode(a.id)

        #expect(vm.nodes.count == 1)
        #expect(vm.connections.allSatisfy { $0.isOrphaned })
        let aToB = vm.connections.first { $0.toNodeID == b.id }!
        #expect(aToB.orphanedFromPos == a.bottomCenter)
        let bToA = vm.connections.first { $0.fromNodeID == b.id }!
        #expect(bToA.orphanedToPos == a.topCenter)
        #expect(vm.startNodeID == nil)
        #expect(vm.connectingFromNodeID == nil)
    }

    @Test func deleteNonexistentNodeIsNoOp() {
        let vm = StoryViewModel()
        vm.nodes = [StoryNode(position: .zero)]
        vm.deleteNode(UUID())
        #expect(vm.nodes.count == 1)
    }

    @Test func toggleSelectionAddsThenRemoves() {
        let vm = StoryViewModel()
        let id = UUID()
        vm.selectedConnectionID = UUID()

        vm.toggleSelection(id)
        #expect(vm.selectedNodeIDs.contains(id))
        #expect(vm.selectedNodeID == id)
        #expect(vm.selectedConnectionID == nil)

        vm.toggleSelection(id)
        #expect(!vm.selectedNodeIDs.contains(id))
        #expect(vm.selectedNodeID == nil)
    }

    @Test func moveNodeAddsDeltaWithoutSnapping() {
        let vm = StoryViewModel()
        let node = StoryNode(position: CGPoint(x: 10, y: 10))
        vm.nodes = [node]
        vm.moveNode(node.id, by: CGSize(width: 5, height: -3))
        #expect(vm.nodes[0].position == CGPoint(x: 15, y: 7))
    }

    @Test func snapNodeToGridRoundsToNearestGridPoint() {
        let vm = StoryViewModel()
        let node = StoryNode(position: CGPoint(x: 15, y: 15))
        vm.nodes = [node]
        vm.snapNodeToGrid(node.id)
        #expect(vm.nodes[0].position == CGPoint(x: 20, y: 20))
    }

    @Test func finishDragAppliesWhenDestinationIsFree() {
        let vm = StoryViewModel()
        let a = StoryNode(id: UUID(), position: .zero)
        let b = StoryNode(id: UUID(), position: CGPoint(x: 500, y: 500))
        vm.nodes = [a, b]
        vm.finishDrag(a.id, by: CGSize(width: 10, height: 10), from: .zero)
        #expect(vm.nodes.first { $0.id == a.id }!.position == CGPoint(x: 20, y: 20))
    }

    @Test func finishDragIsBlockedByOverlap() {
        let vm = StoryViewModel()
        let a = StoryNode(id: UUID(), position: .zero)
        let b = StoryNode(id: UUID(), position: CGPoint(x: 200, y: 0))
        vm.nodes = [a, b]
        vm.finishDrag(a.id, by: CGSize(width: 50, height: 0), from: .zero)
        #expect(vm.nodes.first { $0.id == a.id }!.position == .zero)
    }

    @Test func finishGroupDragMovesAllSelectedNodesTogether() {
        let vm = StoryViewModel()
        let a = StoryNode(id: UUID(), position: CGPoint(x: 0, y: 0))
        let b = StoryNode(id: UUID(), position: CGPoint(x: 300, y: 0))
        let c = StoryNode(id: UUID(), position: CGPoint(x: 900, y: 900))
        vm.nodes = [a, b, c]
        let origins: [UUID: CGPoint] = [a.id: a.position, b.id: b.position]

        vm.finishGroupDrag(ids: [a.id, b.id], by: CGSize(width: 10, height: 10), from: origins)

        #expect(vm.nodes.first { $0.id == a.id }!.position == CGPoint(x: 20, y: 20))
        #expect(vm.nodes.first { $0.id == b.id }!.position == CGPoint(x: 320, y: 20))
        #expect(vm.nodes.first { $0.id == c.id }!.position == CGPoint(x: 900, y: 900))
    }

    @Test func finishGroupDragIsBlockedIfAnyMemberWouldOverlapANonMember() {
        let vm = StoryViewModel()
        let a = StoryNode(id: UUID(), position: CGPoint(x: 0, y: 0))
        let b = StoryNode(id: UUID(), position: CGPoint(x: 300, y: 0))
        let d = StoryNode(id: UUID(), position: CGPoint(x: 400, y: 0))
        vm.nodes = [a, b, d]
        let origins: [UUID: CGPoint] = [a.id: a.position, b.id: b.position]

        vm.finishGroupDrag(ids: [a.id, b.id], by: CGSize(width: 110, height: 0), from: origins)

        #expect(vm.nodes.first { $0.id == a.id }!.position == .zero)
        #expect(vm.nodes.first { $0.id == b.id }!.position == CGPoint(x: 300, y: 0))
    }

    @Test func updateNodeNameChangesAndIgnoresUnchangedValue() {
        let vm = StoryViewModel()
        let node = StoryNode(name: "Original", position: .zero)
        vm.nodes = [node]

        vm.updateNodeName(node.id, "Original")
        #expect(vm.nodes[0].name == "Original")

        vm.updateNodeName(node.id, "Renamed")
        #expect(vm.nodes[0].name == "Renamed")
    }
}

// MARK: - StoryViewModel: Entry codes

@MainActor
@Suite("StoryViewModel entry codes")
struct StoryViewModelEntryCodeTests {

    @Test func addCodeAppendsBlankEntryToTheRightNode() {
        let vm = StoryViewModel()
        let a = StoryNode(position: .zero)
        let b = StoryNode(position: CGPoint(x: 300, y: 0))
        vm.nodes = [a, b]

        vm.addCode(to: a.id)

        #expect(vm.nodes.first { $0.id == a.id }!.codes.count == 1)
        #expect(vm.nodes.first { $0.id == b.id }!.codes.isEmpty)
        #expect(vm.nodes.first { $0.id == a.id }!.codes[0].code == "")
    }

    @Test func addCodeIsNoOpForNonexistentNode() {
        let vm = StoryViewModel()
        vm.nodes = [StoryNode(position: .zero)]
        vm.addCode(to: UUID())
        #expect(vm.nodes[0].codes.isEmpty)
    }

    @Test func addCodeStopsAtMaxEntryCodes() {
        let vm = StoryViewModel()
        let node = StoryNode(position: .zero)
        vm.nodes = [node]

        for _ in 0..<(vm.maxEntryCodes + 2) {
            vm.addCode(to: node.id)
        }

        #expect(vm.nodes[0].codes.count == vm.maxEntryCodes)
    }

    // Each Story Entry supports up to 4 codes; pinned here so a future change
    // to the constant is a deliberate decision, not an accidental regression.
    @Test func maxEntryCodesIsFour() {
        let vm = StoryViewModel()
        #expect(vm.maxEntryCodes == 4)
    }

    @Test func removeCodeDeletesOnlyTheMatchingEntry() {
        let vm = StoryViewModel()
        var node = StoryNode(position: .zero)
        node.codes = [EntryCode(code: "AB12"), EntryCode(code: "X")]
        vm.nodes = [node]
        let keepID = node.codes[1].id

        vm.removeCode(node.codes[0].id, from: node.id)

        #expect(vm.nodes[0].codes.count == 1)
        #expect(vm.nodes[0].codes[0].id == keepID)
    }

    @Test func removeCodeIsNoOpForNonexistentCodeOrNode() {
        let vm = StoryViewModel()
        var node = StoryNode(position: .zero)
        node.codes = [EntryCode(code: "AB12")]
        vm.nodes = [node]

        vm.removeCode(UUID(), from: node.id)
        #expect(vm.nodes[0].codes.count == 1)

        vm.removeCode(node.codes[0].id, from: UUID())
        #expect(vm.nodes[0].codes.count == 1)
    }

    @Test func undoAndRedoRestoreRemovedCode() {
        let vm = StoryViewModel()
        let undoManager = UndoManager()
        vm.undoManager = undoManager
        var node = StoryNode(position: .zero)
        node.codes = [EntryCode(code: "AB12")]
        vm.nodes = [node]
        let codeID = node.codes[0].id

        vm.removeCode(codeID, from: node.id)
        #expect(vm.nodes[0].codes.isEmpty)

        undoManager.undo()
        #expect(vm.nodes[0].codes.map(\.id) == [codeID])

        undoManager.redo()
        #expect(vm.nodes[0].codes.isEmpty)
    }
}

// MARK: - StoryViewModel: Connections

@MainActor
@Suite("StoryViewModel connections")
struct StoryViewModelConnectionTests {

    @Test func addConnectionAppendsAndIncrementsColorIndex() {
        let vm = StoryViewModel()
        let a = StoryNode(position: .zero)
        let b = StoryNode(position: CGPoint(x: 300, y: 0))
        vm.nodes = [a, b]

        vm.addConnection(from: a.id, to: b.id)
        vm.addConnection(from: b.id, to: a.id)

        #expect(vm.connections.count == 2)
        #expect(vm.connections[0].colorIndex == 0)
        #expect(vm.connections[1].colorIndex == 1)
    }

    @Test func addConnectionPreventsSelfLoop() {
        let vm = StoryViewModel()
        let a = StoryNode(position: .zero)
        vm.nodes = [a]
        vm.addConnection(from: a.id, to: a.id)
        #expect(vm.connections.isEmpty)
    }

    @Test func addConnectionPreventsExactDuplicate() {
        let vm = StoryViewModel()
        let a = StoryNode(position: .zero)
        let b = StoryNode(position: CGPoint(x: 300, y: 0))
        vm.nodes = [a, b]
        vm.addConnection(from: a.id, to: b.id)
        vm.addConnection(from: a.id, to: b.id)
        #expect(vm.connections.count == 1)
    }

    @Test func removeConnectionClearsSelection() {
        let vm = StoryViewModel()
        let a = StoryNode(position: .zero)
        let b = StoryNode(position: CGPoint(x: 300, y: 0))
        vm.nodes = [a, b]
        vm.addConnection(from: a.id, to: b.id)
        let connID = vm.connections[0].id
        vm.selectedConnectionID = connID

        vm.removeConnection(connID)

        #expect(vm.connections.isEmpty)
        #expect(vm.selectedConnectionID == nil)
    }

    @Test func outgoingConnectionsExcludesOrphanedAndOtherSources() {
        let vm = StoryViewModel()
        let a = StoryNode(position: .zero)
        let b = StoryNode(position: CGPoint(x: 300, y: 0))
        let c = StoryNode(position: CGPoint(x: 600, y: 0))
        let d = StoryNode(position: CGPoint(x: 900, y: 0))
        vm.nodes = [a, b, c, d]
        vm.addConnection(from: a.id, to: b.id)
        vm.addConnection(from: a.id, to: c.id)
        vm.addConnection(from: a.id, to: d.id)
        vm.addConnection(from: b.id, to: a.id)

        vm.deleteNode(d.id) // orphans the a -> d connection

        let outgoing = vm.outgoingConnections(for: a.id)
        #expect(outgoing.count == 2)
        #expect(outgoing.allSatisfy { $0.target != nil })
        #expect(Set(outgoing.map { $0.target!.id }) == Set([b.id, c.id]))
    }

    @Test func setConnectionPortsUpdateOverrides() {
        let vm = StoryViewModel()
        let a = StoryNode(position: .zero)
        let b = StoryNode(position: CGPoint(x: 300, y: 0))
        vm.nodes = [a, b]
        vm.addConnection(from: a.id, to: b.id)
        let connID = vm.connections[0].id

        vm.setConnectionEntryPort(connID, port: "left")
        vm.setConnectionExitPort(connID, port: "right")
        #expect(vm.connections[0].entryPortOverride == "left")
        #expect(vm.connections[0].exitPortOverride == "right")

        vm.setConnectionEntryPort(connID, port: nil)
        #expect(vm.connections[0].entryPortOverride == nil)
    }
}

// MARK: - StoryViewModel: Multi-select, copy & paste

@MainActor
@Suite("StoryViewModel multi-select and clipboard")
struct StoryViewModelClipboardTests {

    @Test func deleteSelectedNodesOrphansTheirConnections() {
        let vm = StoryViewModel()
        let a = StoryNode(position: .zero)
        let b = StoryNode(position: CGPoint(x: 300, y: 0))
        let c = StoryNode(position: CGPoint(x: 600, y: 0))
        vm.nodes = [a, b, c]
        vm.addConnection(from: a.id, to: b.id)
        vm.addConnection(from: b.id, to: c.id)
        vm.selectedNodeIDs = [a.id, b.id]
        vm.selectedNodeID = a.id

        vm.deleteSelectedNodes()

        #expect(vm.nodes.map(\.id) == [c.id])
        #expect(vm.connections.allSatisfy { $0.isOrphaned })
        #expect(vm.selectedNodeIDs.isEmpty)
        #expect(vm.selectedNodeID == nil)
    }

    @Test func copyThenPasteOffsetsNodesAndRemapsConnections() {
        let vm = StoryViewModel()
        let a = StoryNode(name: "A", dialogue: "hello", position: CGPoint(x: 0, y: 0))
        let b = StoryNode(name: "B", dialogue: "world", position: CGPoint(x: 300, y: 0))
        vm.nodes = [a, b]
        vm.addConnection(from: a.id, to: b.id)
        vm.connections[0].entryPortOverride = "left"
        vm.connections[0].exitPortOverride = "right"
        vm.selectedNodeIDs = [a.id, b.id]

        vm.copySelectedNodes()
        vm.pasteNodes()

        #expect(vm.nodes.count == 4)
        let pastedA = vm.nodes.first { $0.name == "A" && $0.id != a.id }!
        #expect(pastedA.dialogue == "hello")
        #expect(pastedA.position == CGPoint(x: 40, y: 40))

        #expect(vm.connections.count == 2)
        let newConn = vm.connections.last!
        #expect(newConn.entryPortOverride == "left")
        #expect(newConn.exitPortOverride == "right")
        #expect(newConn.fromNodeID != a.id)
        #expect(newConn.toNodeID != b.id)
        #expect(vm.nodes.contains { $0.id == newConn.fromNodeID })
        #expect(vm.nodes.contains { $0.id == newConn.toNodeID })

        // newly pasted nodes are selected
        #expect(vm.selectedNodeIDs.count == 2)
    }

    @Test func pasteWithoutPriorCopyIsNoOp() {
        let vm = StoryViewModel()
        vm.pasteNodes()
        #expect(vm.nodes.isEmpty)
    }
}

// MARK: - StoryViewModel: Groups

@MainActor
@Suite("StoryViewModel groups")
struct StoryViewModelGroupTests {

    @Test func addGroupSelectsItAndClearsOtherSelection() {
        let vm = StoryViewModel()
        vm.selectedNodeID = UUID()
        vm.selectedNodeIDs = [UUID()]
        vm.selectedConnectionID = UUID()
        vm.isDrawingGroup = true

        vm.addGroup(worldRect: CGRect(x: 0, y: 0, width: 200, height: 200))

        #expect(vm.groups.count == 1)
        #expect(vm.selectedGroupID == vm.groups[0].id)
        #expect(vm.selectedNodeID == nil)
        #expect(vm.selectedNodeIDs.isEmpty)
        #expect(vm.selectedConnectionID == nil)
        #expect(vm.isDrawingGroup == false)
    }

    @Test func toggleGroupPinFlipsFlag() {
        let vm = StoryViewModel()
        vm.groups = [StoryGroup(rect: CGRect(x: 0, y: 0, width: 100, height: 100))]
        let id = vm.groups[0].id

        vm.toggleGroupPin(id)
        #expect(vm.groups[0].isPinned == true)

        vm.toggleGroupPin(id)
        #expect(vm.groups[0].isPinned == false)
    }

    @Test func moveGroupShiftsOrigin() {
        let vm = StoryViewModel()
        vm.groups = [StoryGroup(rect: CGRect(x: 10, y: 10, width: 100, height: 100))]
        let id = vm.groups[0].id

        vm.moveGroup(id, by: CGSize(width: 5, height: -5))

        #expect(vm.groups[0].rect.origin == CGPoint(x: 15, y: 5))
    }

    @Test func moveGroupWithContentsMovesGroupAndContainedNodes() {
        let vm = StoryViewModel()
        let node = StoryNode(position: CGPoint(x: 20, y: 20))
        vm.nodes = [node]
        vm.groups = [StoryGroup(rect: CGRect(x: 0, y: 0, width: 100, height: 100))]
        let groupID = vm.groups[0].id

        vm.moveGroupWithContents(groupID, by: CGSize(width: 10, height: 10), nodesInside: [node.id])

        #expect(vm.groups[0].rect.origin == CGPoint(x: 10, y: 10))
        #expect(vm.nodes[0].position == CGPoint(x: 30, y: 30))
    }

    @Test func resizeGroupClampsToMinimumSize() {
        let vm = StoryViewModel()
        vm.groups = [StoryGroup(rect: CGRect(x: 0, y: 0, width: 150, height: 100))]
        let id = vm.groups[0].id

        vm.resizeGroup(id, by: CGSize(width: 50, height: 50))
        #expect(vm.groups[0].rect.size == CGSize(width: 200, height: 150))

        vm.resizeGroup(id, by: CGSize(width: -1000, height: -1000))
        #expect(vm.groups[0].rect.size == CGSize(width: 120, height: 80))
    }

    @Test func deleteGroupRemovesItAndClearsSelection() {
        let vm = StoryViewModel()
        vm.groups = [StoryGroup(rect: CGRect(x: 0, y: 0, width: 100, height: 100))]
        let id = vm.groups[0].id
        vm.selectedGroupID = id

        vm.deleteGroup(id)

        #expect(vm.groups.isEmpty)
        #expect(vm.selectedGroupID == nil)
    }

    @Test func renameGroupFallsBackToDefaultWhenEmpty() {
        let vm = StoryViewModel()
        vm.groups = [StoryGroup(rect: CGRect(x: 0, y: 0, width: 100, height: 100))]
        let id = vm.groups[0].id

        vm.renameGroup(id, "")
        #expect(vm.groups[0].name == "Group")

        vm.renameGroup(id, "Act 2")
        #expect(vm.groups[0].name == "Act 2")
    }
}

// MARK: - StoryViewModel: Document state & undo

@MainActor
@Suite("StoryViewModel document state")
struct StoryViewModelDocumentTests {

    @Test func documentTitleDefaultsToUntitled() {
        let vm = StoryViewModel()
        #expect(vm.documentTitle == "Untitled")
    }

    @Test func documentTitleUsesFileNameWithoutExtension() {
        let vm = StoryViewModel()
        vm.currentFileURL = URL(fileURLWithPath: "/tmp/MyStory.mpst")
        #expect(vm.documentTitle == "MyStory")
    }

    @Test func undoAndRedoRestoreAddedNode() {
        let vm = StoryViewModel()
        let undoManager = UndoManager()
        vm.undoManager = undoManager

        vm.addNode(at: CGPoint(x: 100, y: 100))
        #expect(vm.nodes.count == 1)

        undoManager.undo()
        #expect(vm.nodes.isEmpty)

        undoManager.redo()
        #expect(vm.nodes.count == 1)
    }
}

// MARK: - primaryConnections (bidirectional pairing)

@Suite("primaryConnections")
struct PrimaryConnectionsTests {

    @Test func lonelyConnectionHasNoReverse() {
        let a = UUID(), b = UUID()
        let conn = NodeConnection(fromNodeID: a, toNodeID: b)

        let pairs = primaryConnections([conn])

        #expect(pairs.count == 1)
        #expect(pairs[0].primary.id == conn.id)
        #expect(pairs[0].reverse == nil)
    }

    @Test func mutualConnectionsCollapseIntoOnePairedEntry() {
        let a = UUID(), b = UUID()
        let aToB = NodeConnection(fromNodeID: a, toNodeID: b)
        let bToA = NodeConnection(fromNodeID: b, toNodeID: a)

        let pairs = primaryConnections([aToB, bToA])

        #expect(pairs.count == 1)
        #expect(pairs[0].primary.id == aToB.id)
        #expect(pairs[0].reverse?.id == bToA.id)
    }

    @Test func eachConnectionAppearsExactlyOnceAcrossAllPairs() {
        let a = UUID(), b = UUID(), c = UUID()
        let aToB = NodeConnection(fromNodeID: a, toNodeID: b)
        let bToA = NodeConnection(fromNodeID: b, toNodeID: a)
        let bToC = NodeConnection(fromNodeID: b, toNodeID: c)

        let pairs = primaryConnections([aToB, bToA, bToC])

        let allIDs = pairs.flatMap { [$0.primary.id] + ($0.reverse.map { [$0.id] } ?? []) }
        #expect(Set(allIDs) == Set([aToB.id, bToA.id, bToC.id]))
        #expect(allIDs.count == 3)
    }

    @Test func orphanedConnectionsAreNeverPairedEvenIfEndpointsMirror() {
        let a = UUID(), b = UUID()
        var aToB = NodeConnection(fromNodeID: a, toNodeID: b)
        aToB.isOrphaned = true
        let bToA = NodeConnection(fromNodeID: b, toNodeID: a)

        let pairs = primaryConnections([aToB, bToA])

        #expect(pairs.count == 2)
        #expect(pairs.allSatisfy { $0.reverse == nil })
    }
}

// MARK: - CodeIndexView

@MainActor
@Suite("CodeIndexView")
struct CodeIndexViewTests {

    @Test func truncatedDescriptionLeavesShortTextUnchanged() {
        let view = CodeIndexView(vm: StoryViewModel(), isCollapsed: .constant(false))
        #expect(view.truncatedDescription("Short") == "Short")
        #expect(view.truncatedDescription("Exactly 15 char") == "Exactly 15 char")
    }

    @Test func truncatedDescriptionCutsLongTextAndAppendsEllipsis() {
        let view = CodeIndexView(vm: StoryViewModel(), isCollapsed: .constant(false))
        #expect(view.truncatedDescription("This description is much too long") == "This descriptio...")
    }

    @Test func sortedCodesDedupesAndPrefersFirstNonEmptyDescription() {
        let vm = StoryViewModel()
        vm.nodes = [
            StoryNode(codes: [EntryCode(code: "AB12", description: "Has the key")]),
            StoryNode(codes: [EntryCode(code: "AB12", description: ""),
                              EntryCode(code: "X", description: "Short one")]),
        ]
        let view = CodeIndexView(vm: vm, isCollapsed: .constant(false))

        let codes = view.sortedCodes
        #expect(codes.count == 2)
        #expect(codes.first { $0.code == "AB12" }?.description == "Has the key")
    }

    @Test func sortedCodesExcludesBlankCodesAndTrimsWhitespace() {
        let vm = StoryViewModel()
        vm.nodes = [StoryNode(codes: [EntryCode(code: "   ", description: "ignored"),
                                      EntryCode(code: "  Z9 ", description: " trimmed ")])]
        let view = CodeIndexView(vm: vm, isCollapsed: .constant(false))

        let codes = view.sortedCodes
        #expect(codes.count == 1)
        #expect(codes[0].code == "Z9")
        #expect(codes[0].description == "trimmed")
    }
}

// MARK: - StoryViewModel: replaceIDReferences (Export as Text)

@MainActor
@Suite("replaceIDReferences")
struct ReplaceIDReferencesTests {

    @Test func replacesMatchedReferenceWithEntryNumber() {
        let vm = StoryViewModel()
        let result = vm.replaceIDReferences(in: "Go to {1A2B3C4D/Chapter Two}", using: ["1A2B3C4D": 3])
        #expect(result == "Go to → Entry 3")
    }

    @Test func leavesUnmatchedReferenceUnchanged() {
        let vm = StoryViewModel()
        let text = "Go to {1A2B3C4D/Chapter Two}"
        let result = vm.replaceIDReferences(in: text, using: [:])
        #expect(result == text)
    }

    @Test func leavesTextWithoutAnyReferenceUnchanged() {
        let vm = StoryViewModel()
        let text = "Just plain dialogue, no links here."
        let result = vm.replaceIDReferences(in: text, using: ["1A2B3C4D": 1])
        #expect(result == text)
    }

    @Test func replacesMultipleReferencesIndependently() {
        let vm = StoryViewModel()
        let text = "First {11111111/A} then {22222222/B} then {33333333/C}"
        let result = vm.replaceIDReferences(in: text, using: ["11111111": 1, "33333333": 3])
        #expect(result == "First → Entry 1 then {22222222/B} then → Entry 3")
    }
}

// MARK: - toggleBulletList

@MainActor
@Suite("toggleBulletList")
struct ToggleBulletListTests {

    // No NSTextView is focused in the unit test environment, so these exercise
    // the fallback path that appends a bullet directly to the bound text.

    @Test func appendsBulletWithoutLeadingNewlineWhenTextIsEmpty() {
        var text = AttributedString("")
        toggleBulletList(text: Binding(get: { text }, set: { text = $0 }))
        #expect(String(text.characters) == "• ")
    }

    @Test func appendsBulletWithLeadingNewlineWhenTextIsNotEmpty() {
        var text = AttributedString("Existing line")
        toggleBulletList(text: Binding(get: { text }, set: { text = $0 }))
        #expect(String(text.characters) == "Existing line\n• ")
    }
}

// MARK: - StoryViewModel: GitHub push (parsing & request-body helpers)
//
// Only the pure, no-I/O pieces of the GitHub push feature are tested here.
// The actual network call and GitHubTokenStore's Keychain access are
// deliberately left untested: hitting api.github.com needs a real token and
// network access, and exercising Keychain from an automated test risks
// overwriting whatever token the person running the tests already saved.

@MainActor
@Suite("parseGitHubRepo")
struct ParseGitHubRepoTests {

    @Test func parsesOwnerAndRepoFromASlashSeparatedSetting() {
        let vm = StoryViewModel()
        let result = vm.parseGitHubRepo("HuckleberryCarignan/stories")
        #expect(result?.owner == "HuckleberryCarignan")
        #expect(result?.repo == "stories")
    }

    @Test func returnsNilWhenThereIsNoSlash() {
        let vm = StoryViewModel()
        #expect(vm.parseGitHubRepo("justonename") == nil)
    }

    @Test func returnsNilWhenEitherHalfIsBlank() {
        let vm = StoryViewModel()
        #expect(vm.parseGitHubRepo("/stories") == nil)
        #expect(vm.parseGitHubRepo("HuckleberryCarignan/") == nil)
    }

    @Test func returnsNilForAnEmptySetting() {
        let vm = StoryViewModel()
        #expect(vm.parseGitHubRepo("") == nil)
    }

    @Test func onlySplitsOnTheFirstSlash() {
        let vm = StoryViewModel()
        let result = vm.parseGitHubRepo("owner/repo/extra")
        #expect(result?.owner == "owner")
        #expect(result?.repo == "repo/extra")
    }
}

// MARK: - StoryViewModel: resolveGitHubBranch

@MainActor
@Suite("resolveGitHubBranch")
struct ResolveGitHubBranchTests {

    @Test func defaultsToMainWhenBlank() {
        let vm = StoryViewModel()
        #expect(vm.resolveGitHubBranch("") == "main")
    }

    @Test func keepsAnExplicitlyConfiguredBranch() {
        let vm = StoryViewModel()
        #expect(vm.resolveGitHubBranch("develop") == "develop")
    }
}

// MARK: - StoryViewModel: githubCommitBody

@MainActor
@Suite("githubCommitBody")
struct GitHubCommitBodyTests {

    @Test func includesBase64ContentMessageAndBranch() {
        let vm = StoryViewModel()
        let data = Data("hello".utf8)
        let body = vm.githubCommitBody(path: "Story.mpst", contentData: data, branch: "main", existingSHA: nil)
        #expect(body["content"] as? String == data.base64EncodedString())
        #expect(body["branch"] as? String == "main")
        #expect((body["message"] as? String)?.contains("Story.mpst") == true)
    }

    @Test func omitsSHAWhenCreatingANewFile() {
        let vm = StoryViewModel()
        let body = vm.githubCommitBody(path: "Story.mpst", contentData: Data(), branch: "main", existingSHA: nil)
        #expect(body["sha"] == nil)
    }

    @Test func includesSHAWhenUpdatingAnExistingFile() {
        let vm = StoryViewModel()
        let body = vm.githubCommitBody(path: "Story.mpst", contentData: Data(), branch: "main", existingSHA: "abc123")
        #expect(body["sha"] as? String == "abc123")
    }
}

// MARK: - StoryViewModel: addCode(to:code:description:)

@MainActor
@Suite("StoryViewModel addCode with text")
struct StoryViewModelAddCodeTextTests {

    @Test func uppercasesStripsNonAlphanumericsAndLimitsLength() {
        let vm = StoryViewModel()
        let node = StoryNode(position: .zero)
        vm.nodes = [node]

        let added = vm.addCode(to: node.id, code: "a-b 1!2xyz", description: "Desc")

        #expect(added)
        #expect(vm.nodes[0].codes[0].code == "AB12")
        #expect(vm.nodes[0].codes[0].description == "Desc")
    }

    @Test func truncatesDescriptionToThirtyCharacters() {
        let vm = StoryViewModel()
        let node = StoryNode(position: .zero)
        vm.nodes = [node]

        vm.addCode(to: node.id, code: "A", description: String(repeating: "x", count: 50))

        #expect(vm.nodes[0].codes[0].description.count == 30)
    }

    @Test func rejectsCodesThatAreBlankAfterSanitizing() {
        let vm = StoryViewModel()
        let node = StoryNode(position: .zero)
        vm.nodes = [node]

        #expect(vm.addCode(to: node.id, code: " -!? ", description: "x") == false)
        #expect(vm.nodes[0].codes.isEmpty)
    }

    @Test func rejectsWhenEntryIsFullOrMissing() {
        let vm = StoryViewModel()
        var node = StoryNode(position: .zero)
        node.codes = (0..<vm.maxEntryCodes).map { EntryCode(code: "C\($0)") }
        vm.nodes = [node]

        #expect(vm.addCode(to: node.id, code: "NEW", description: "") == false)
        #expect(vm.addCode(to: UUID(), code: "NEW", description: "") == false)
        #expect(vm.nodes[0].codes.count == vm.maxEntryCodes)
    }
}

// MARK: - StoryDocument

@MainActor
@Suite("StoryDocument")
struct StoryDocumentTests {

    @Test func codableRoundTripPreservesEverything() throws {
        let a = StoryNode(name: "A", position: .zero)
        let b = StoryNode(name: "B", position: CGPoint(x: 300, y: 0))
        let conn = NodeConnection(fromNodeID: a.id, toNodeID: b.id, colorIndex: 2)
        let group = StoryGroup(rect: CGRect(x: 0, y: 0, width: 400, height: 200))
        let doc = StoryDocument(nodes: [a, b], connections: [conn], groups: [group])

        let decoded = try JSONDecoder().decode(StoryDocument.self,
                                               from: JSONEncoder().encode(doc))

        #expect(decoded.nodes == [a, b])
        #expect(decoded.connections == [conn])
        #expect(decoded.groups == [group])
        #expect(decoded.version == 1)
    }
}

// MARK: - StoryViewModel: Save / load & change tracking

@MainActor
@Suite("StoryViewModel persistence")
struct StoryViewModelPersistenceTests {

    private func tempURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("test-\(UUID().uuidString).mpst")
    }

    @Test func editsMarkDocumentAsUnsaved() {
        let vm = StoryViewModel()
        #expect(vm.hasUnsavedChanges == false)
        vm.addNode(at: .zero)
        #expect(vm.hasUnsavedChanges == true)
    }

    @Test func saveThenLoadRoundTripsAndClearsUnsavedFlag() {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let vm = StoryViewModel()
        let a = StoryNode(name: "A", dialogue: "hello", position: .zero)
        let b = StoryNode(name: "B", position: CGPoint(x: 300, y: 0))
        vm.nodes = [a, b]
        vm.addConnection(from: a.id, to: b.id)
        vm.groups = [StoryGroup(name: "Act 1", rect: CGRect(x: 0, y: 0, width: 500, height: 300))]
        vm.currentFileURL = url
        vm.saveDocument()
        #expect(vm.hasUnsavedChanges == false)

        let loaded = StoryViewModel()
        loaded.loadFromDisk(url: url)

        #expect(loaded.nodes == vm.nodes)
        #expect(loaded.connections == vm.connections)
        #expect(loaded.groups == vm.groups)
        #expect(loaded.currentFileURL == url)
        #expect(loaded.hasUnsavedChanges == false)
    }

    @Test func savingDropsBlankCodesButKeepsRealOnes() {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let vm = StoryViewModel()
        var node = StoryNode(position: .zero)
        node.codes = [EntryCode(code: ""), EntryCode(code: "  "), EntryCode(code: "AB12")]
        vm.nodes = [node]
        vm.currentFileURL = url
        vm.saveDocument()

        let loaded = StoryViewModel()
        loaded.loadFromDisk(url: url)
        #expect(loaded.nodes[0].codes.map(\.code) == ["AB12"])
        // In-memory scratch codes are untouched by saving.
        #expect(vm.nodes[0].codes.count == 3)
    }

    @Test func loadClearsSelectionState() {
        let url = tempURL()
        defer { try? FileManager.default.removeItem(at: url) }

        let source = StoryViewModel()
        source.nodes = [StoryNode(position: .zero)]
        source.currentFileURL = url
        source.saveDocument()

        let vm = StoryViewModel()
        vm.selectedNodeID = UUID()
        vm.selectedNodeIDs = [UUID()]
        vm.selectedConnectionID = UUID()
        vm.connectingFromNodeID = UUID()
        vm.loadFromDisk(url: url)

        #expect(vm.selectedNodeID == nil)
        #expect(vm.selectedNodeIDs.isEmpty)
        #expect(vm.selectedConnectionID == nil)
        #expect(vm.connectingFromNodeID == nil)
    }
}

// MARK: - StoryViewModel: Snapping, selection & undo extras

@MainActor
@Suite("StoryViewModel misc behavior")
struct StoryViewModelMiscTests {

    @Test func selectedNodeReturnsMatchingNodeOrNil() {
        let vm = StoryViewModel()
        let node = StoryNode(name: "Pick me", position: .zero)
        vm.nodes = [node]
        #expect(vm.selectedNode == nil)
        vm.selectedNodeID = node.id
        #expect(vm.selectedNode?.name == "Pick me")
        vm.selectedNodeID = UUID()
        #expect(vm.selectedNode == nil)
    }

    @Test func snapDisabledLeavesDropPositionUnrounded() {
        let vm = StoryViewModel()
        vm.snapEnabled = false
        let node = StoryNode(position: .zero)
        vm.nodes = [node]
        vm.finishDrag(node.id, by: CGSize(width: 13, height: 7), from: .zero)
        #expect(vm.nodes[0].position == CGPoint(x: 13, y: 7))
    }

    @Test func addConnectionAllowedAgainAfterOriginalWasOrphaned() {
        let vm = StoryViewModel()
        let a = StoryNode(position: .zero)
        let b = StoryNode(position: CGPoint(x: 300, y: 0))
        vm.nodes = [a, b]
        vm.addConnection(from: a.id, to: b.id)
        vm.connections[0].isOrphaned = true

        vm.addConnection(from: a.id, to: b.id)

        #expect(vm.connections.count == 2)
    }

    @Test func deleteNodeClearsSelectionAndUndoRestoresIt() {
        let vm = StoryViewModel()
        let undoManager = UndoManager()
        vm.undoManager = undoManager
        let a = StoryNode(position: .zero)
        let b = StoryNode(position: CGPoint(x: 300, y: 0))
        vm.nodes = [a, b]
        vm.addConnection(from: a.id, to: b.id)
        vm.selectedNodeIDs = [a.id]
        vm.selectedNodeID = a.id

        vm.deleteNode(a.id)
        #expect(vm.selectedNodeID == nil)
        #expect(vm.selectedNodeIDs.isEmpty)

        undoManager.undo()
        #expect(vm.nodes.count == 2)
        #expect(vm.connections.allSatisfy { !$0.isOrphaned })
    }

    @Test func undoRestoresRemovedConnection() {
        let vm = StoryViewModel()
        let undoManager = UndoManager()
        vm.undoManager = undoManager
        let a = StoryNode(position: .zero)
        let b = StoryNode(position: CGPoint(x: 300, y: 0))
        vm.nodes = [a, b]
        // Set directly so setup doesn't register an undo that shares this run-loop undo group.
        vm.connections = [NodeConnection(fromNodeID: a.id, toNodeID: b.id)]
        let id = vm.connections[0].id

        vm.removeConnection(id)
        #expect(vm.connections.isEmpty)

        undoManager.undo()
        #expect(vm.connections.map(\.id) == [id])
    }

    @Test func addGroupCyclesColorIndexes() {
        let vm = StoryViewModel()
        let rect = CGRect(x: 0, y: 0, width: 100, height: 100)
        vm.addGroup(worldRect: rect)
        vm.addGroup(worldRect: rect)
        #expect(vm.groups[0].colorIndex == 0)
        #expect(vm.groups[1].colorIndex == 1)
    }

    @Test func moveAndResizeNonexistentGroupAreNoOps() {
        let vm = StoryViewModel()
        vm.groups = [StoryGroup(rect: CGRect(x: 0, y: 0, width: 200, height: 200))]
        let before = vm.groups
        vm.moveGroup(UUID(), by: CGSize(width: 10, height: 10))
        vm.resizeGroup(UUID(), by: CGSize(width: 10, height: 10))
        #expect(vm.groups == before)
    }

    @Test func copyWithNothingSelectedLeavesPasteAsNoOp() {
        let vm = StoryViewModel()
        vm.nodes = [StoryNode(position: .zero)]
        vm.copySelectedNodes()
        vm.pasteNodes()
        #expect(vm.nodes.count == 1)
    }

    @Test func copyIgnoresConnectionsLeavingTheSelection() {
        let vm = StoryViewModel()
        let a = StoryNode(position: .zero)
        let b = StoryNode(position: CGPoint(x: 300, y: 0))
        vm.nodes = [a, b]
        vm.addConnection(from: a.id, to: b.id)
        vm.selectedNodeIDs = [a.id]

        vm.copySelectedNodes()
        vm.pasteNodes()

        #expect(vm.nodes.count == 3)
        #expect(vm.connections.count == 1)
    }
}

// MARK: - StoryViewModel: Undo coverage for remaining edit actions

@MainActor
@Suite("StoryViewModel undo coverage")
struct StoryViewModelUndoCoverageTests {

    @Test func undoRestoresPreviousNodeName() {
        let vm = StoryViewModel()
        let undoManager = UndoManager()
        vm.undoManager = undoManager
        vm.nodes = [StoryNode(name: "Original", position: .zero)]

        vm.updateNodeName(vm.nodes[0].id, "Renamed")
        undoManager.undo()

        #expect(vm.nodes[0].name == "Original")
    }

    @Test func undoRestoresDeletedGroup() {
        let vm = StoryViewModel()
        let undoManager = UndoManager()
        vm.undoManager = undoManager
        vm.groups = [StoryGroup(name: "Act 1", rect: CGRect(x: 0, y: 0, width: 200, height: 200))]
        let id = vm.groups[0].id

        vm.deleteGroup(id)
        #expect(vm.groups.isEmpty)

        undoManager.undo()
        #expect(vm.groups.map(\.id) == [id])
    }

    @Test func undoRevertsGroupPinToggle() {
        let vm = StoryViewModel()
        let undoManager = UndoManager()
        vm.undoManager = undoManager
        vm.groups = [StoryGroup(rect: CGRect(x: 0, y: 0, width: 100, height: 100))]

        vm.toggleGroupPin(vm.groups[0].id)
        #expect(vm.groups[0].isPinned)

        undoManager.undo()
        #expect(vm.groups[0].isPinned == false)
    }

    @Test func undoRevertsGroupDragOfNodes() {
        let vm = StoryViewModel()
        let undoManager = UndoManager()
        vm.undoManager = undoManager
        let a = StoryNode(position: .zero)
        let b = StoryNode(position: CGPoint(x: 300, y: 0))
        vm.nodes = [a, b]

        vm.finishGroupDrag(ids: [a.id, b.id], by: CGSize(width: 40, height: 40),
                           from: [a.id: a.position, b.id: b.position])
        #expect(vm.nodes[0].position == CGPoint(x: 40, y: 40))

        undoManager.undo()
        #expect(vm.nodes[0].position == a.position)
        #expect(vm.nodes[1].position == b.position)
    }

    @Test func undoClearsSelectionSoNoStaleIDsLinger() {
        let vm = StoryViewModel()
        let undoManager = UndoManager()
        vm.undoManager = undoManager

        vm.addNode(at: .zero)
        #expect(vm.selectedNodeID != nil)

        undoManager.undo()
        #expect(vm.selectedNodeID == nil)
        #expect(vm.selectedNodeIDs.isEmpty)
    }
}
