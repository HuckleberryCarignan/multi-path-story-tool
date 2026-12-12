import SwiftUI

private let routingBuffer: CGFloat = 10
private let sideMargin:    CGFloat = 50
private let bridgeRadius:  CGFloat = 7

// Which face of a node a connection touches (exit from source, entry into target).
private enum Port: CaseIterable {
    case top, bottom, left, right

    init?(_ raw: String) {
        switch raw {
        case "top":    self = .top
        case "bottom": self = .bottom
        case "left":   self = .left
        case "right":  self = .right
        default:       return nil
        }
    }

    var rawString: String {
        switch self { case .top: return "top"; case .bottom: return "bottom"
                      case .left: return "left"; case .right: return "right" }
    }

    var displayName: String {
        switch self { case .top: return "Top"; case .bottom: return "Bottom"
                      case .left: return "Left"; case .right: return "Right" }
    }

    // Unit vector pointing AWAY from the node face.
    var dx: CGFloat { self == .left ? -1 : self == .right ?  1 : 0 }
    var dy: CGFloat { self == .top  ? -1 : self == .bottom ? 1 : 0 }

    func portCenter(of node: StoryNode, offset: CGSize = .zero, scale: CGFloat = 1) -> CGPoint {
        let px = node.position.x + offset.width  / scale
        let py = node.position.y + offset.height / scale
        switch self {
        case .top:    return CGPoint(x: px + nodeWidth  / 2, y: py)
        case .bottom: return CGPoint(x: px + nodeWidth  / 2, y: py + nodeHeight)
        case .left:   return CGPoint(x: px,                  y: py + nodeHeight / 2)
        case .right:  return CGPoint(x: px + nodeWidth,      y: py + nodeHeight / 2)
        }
    }
}

private struct PortAssignment {
    let from:      CGPoint
    let to:        CGPoint
    let exitPort:  Port
    let entryPort: Port
}

private struct ConnPathData {
    let id: UUID
    let reverseID: UUID?
    let path: Path
    let color: Color
    let approach: CGPoint
    let tip: CGPoint
    let samples: [CGPoint]
    // Set when this connection has a reverse partner (B→A alongside A→B) so a
    // second arrowhead is drawn at the start of the line, pointing back into
    // the source node, instead of rendering the reverse edge as its own line.
    let reverseTip: CGPoint?
    let reverseApproach: CGPoint?

    func isSelected(_ selectedID: UUID?) -> Bool {
        selectedID != nil && (selectedID == id || selectedID == reverseID)
    }
}

// Routed paths and crossing points, computed in scaled world space (zoom
// applied, pan NOT applied). Panning only translates everything, so this
// layout stays valid while the canvas is dragged or scrolled.
private struct ConnectionLayout {
    let pathData:  [ConnPathData]
    let underGaps: [Int: [CGPoint]]
}

// Holds the last computed layout so a pan-only re-render skips the expensive
// routing and crossing-detection passes. Keyed on just the inputs that affect
// geometry, so selection changes or dialogue edits don't invalidate it either.
private final class ConnectionLayoutCache {
    struct NodeGeometry: Equatable {
        let id: UUID
        let position: CGPoint
        let width: CGFloat
        let height: CGFloat
    }

    struct Key: Equatable {
        let nodes:       [NodeGeometry]
        let connections: [NodeConnection]
        let dragOffsets: [UUID: CGSize]
        let scale:       CGFloat
    }

    private var key: Key?
    private var layout: ConnectionLayout?

    func layout(for newKey: Key, compute: () -> ConnectionLayout) -> ConnectionLayout {
        if let layout, key == newKey { return layout }
        let fresh = compute()
        key    = newKey
        layout = fresh
        return fresh
    }
}

// Pairs up A→B with its reverse B→A (when both exist and neither is orphaned)
// so the two render as a single line with arrows at both ends rather than two
// overlapping, independently-routed lines. Each connection appears exactly
// once: either as a lone primary, or as a (primary, reverse) pair.
func primaryConnections(_ connections: [NodeConnection]) -> [(primary: NodeConnection, reverse: NodeConnection?)] {
    var consumed: Set<UUID> = []
    var result: [(primary: NodeConnection, reverse: NodeConnection?)] = []
    for conn in connections {
        if consumed.contains(conn.id) { continue }
        guard !conn.isOrphaned else { result.append((conn, nil)); continue }
        if let rev = connections.first(where: {
            !$0.isOrphaned && $0.id != conn.id &&
            $0.fromNodeID == conn.toNodeID && $0.toNodeID == conn.fromNodeID
        }) {
            consumed.insert(rev.id)
            result.append((conn, rev))
        } else {
            result.append((conn, nil))
        }
    }
    return result
}

// Assigns each connection its (exitPort, entryPort) pair.
// Rules:
//   • A side already used as an ENTRY on a node is locked — no further entries there.
//   • A side may not be used as an EXIT on a node if another connection is already
//     entering through that same side (visual conflict at the same port).
// Processing order: natural (creation) order of connections — stable across frames.
// For each connection the cheapest non-conflicting port pair (by port-center distance) wins.
private func computePortAssignments(
    connections:  [NodeConnection],
    nodes:        [StoryNode],
    dragOffsets:  [UUID: CGSize],
    canvasScale:  CGFloat
) -> [UUID: PortAssignment] {
    let s = canvasScale
    func offset(_ id: UUID) -> CGSize { dragOffsets[id] ?? .zero }

    var result    = [UUID: PortAssignment]()
    var entryUsed = [UUID: Set<Port>]()   // nodeID → ports locked as entry

    for conn in connections {
        if conn.isOrphaned {
            let from = conn.orphanedFromPos
                ?? nodes.first { $0.id == conn.fromNodeID }?.bottomCenter ?? .zero
            let to   = conn.orphanedToPos
                ?? nodes.first { $0.id == conn.toNodeID  }?.topCenter    ?? .zero
            result[conn.id] = PortAssignment(from: from, to: to,
                                              exitPort: .bottom, entryPort: .top)
            continue
        }
        guard let src = nodes.first(where: { $0.id == conn.fromNodeID }),
              let dst = nodes.first(where: { $0.id == conn.toNodeID }) else { continue }

        let fo = offset(src.id), to_ = offset(dst.id)
        let blockedExit = entryUsed[src.id] ?? []  // sides where others enter src

        // Use per-connection overrides when set; entry defaults to top,
        // exit defaults to the face closest to the entry port.
        let entryPort: Port = conn.entryPortOverride.flatMap { Port($0) } ?? .top
        let toPt = entryPort.portCenter(of: dst, offset: to_, scale: s)

        let exitPort: Port
        if let raw = conn.exitPortOverride, let overridden = Port(raw),
           !blockedExit.contains(overridden) {
            exitPort = overridden
        } else {
            var best: (exit: Port, dist: CGFloat)? = nil
            for ep in Port.allCases where !blockedExit.contains(ep) {
                let fromPt = ep.portCenter(of: src, offset: fo, scale: s)
                let d = hypot(toPt.x - fromPt.x, toPt.y - fromPt.y)
                if best == nil || d < best!.dist { best = (ep, d) }
            }
            guard let chosen = best else { continue }
            exitPort = chosen.exit
        }

        entryUsed[dst.id, default: []].insert(entryPort)
        result[conn.id] = PortAssignment(
            from:      exitPort.portCenter(of: src, offset: fo,  scale: s),
            to:        toPt,
            exitPort:  exitPort,
            entryPort: entryPort
        )
    }
    return result
}

// MARK: - Visual layer

struct ConnectionLinesView: View {
    var vm: StoryViewModel
    var canvasOffset: CGSize
    var dragOffsets: [UUID: CGSize] = [:]
    var canvasScale: CGFloat = 1.0

    @State private var cache = ConnectionLayoutCache()

    var body: some View {
        let connections  = vm.connections
        let nodes        = vm.nodes
        let selectedID   = vm.selectedConnectionID
        let offset       = canvasOffset
        let drags        = dragOffsets
        let scale        = canvasScale
        // Computed once so both the canvas and the handle overlay share the same layout.
        // Cheap relative to routing, and the handles need it in sync with the current frame.
        let assignments  = computePortAssignments(
            connections: connections, nodes: nodes,
            dragOffsets: drags, canvasScale: scale
        )

        // Routed once per connection so the canvas drawing, crossing detection,
        // and the code-word label all agree on exactly the same curve. Cached
        // across pan-only frames, where none of the geometry inputs change.
        let key = ConnectionLayoutCache.Key(
            nodes: nodes.map { .init(id: $0.id, position: $0.position, width: $0.width, height: $0.height) },
            connections: connections, dragOffsets: drags, scale: scale
        )
        let layout = cache.layout(for: key) {
            let xform = CGAffineTransform(scaleX: scale, y: scale)
            let pathData = buildPathData(connections: connections, nodes: nodes,
                                          assignments: assignments, xform: xform)
            return ConnectionLayout(pathData: pathData, underGaps: findUnderGaps(pathData))
        }
        let pathData  = layout.pathData
        let underGaps = layout.underGaps

        ZStack {
            Canvas { ctx, _ in
                // Layout is in scaled world space; shift it by the current pan.
                ctx.translateBy(x: offset.width, y: offset.height)

                // Draw each path; stamp bridge knockouts where it goes "under"
                let bgColor = Color(nsColor: .windowBackgroundColor)
                for (i, pd) in pathData.enumerated() {
                    let isSelected = pd.isSelected(selectedID)
                    if isSelected {
                        ctx.stroke(pd.path, with: .color(.white.opacity(0.9)),
                                   style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        ctx.stroke(pd.path, with: .color(.accentColor.opacity(0.45)),
                                   style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    }
                    ctx.stroke(pd.path, with: .color(pd.color),
                               style: StrokeStyle(lineWidth: isSelected ? 3.5 : 2.5, lineCap: .round))
                    drawArrowHead(ctx: ctx, tip: pd.tip, approach: pd.approach, color: pd.color)
                    if let reverseTip = pd.reverseTip, let reverseApproach = pd.reverseApproach {
                        drawArrowHead(ctx: ctx, tip: reverseTip, approach: reverseApproach, color: pd.color)
                    }

                    if let gaps = underGaps[i] {
                        let r = bridgeRadius
                        for pt in gaps {
                            ctx.fill(
                                Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r,
                                                       width: r * 2, height: r * 2)),
                                with: .color(bgColor)
                            )
                        }
                    }
                }
            }
            .allowsHitTesting(false)

            // Draggable port handles — shown over the selected connection.
            endpointHandles(connections: connections, nodes: nodes,
                            assignments: assignments, selectedID: selectedID,
                            offset: offset, scale: scale)

            // Editable code-word box, centred halfway along each line.
            codeLabels(pathData: pathData, selectedID: selectedID, offset: offset)
        }
    }

    // Finds where each pair of lines crosses, recording gap centres on the
    // earlier ("under") path so a bridge knockout can be stamped there.
    private func findUnderGaps(_ pathData: [ConnPathData]) -> [Int: [CGPoint]] {
        var underGaps: [Int: [CGPoint]] = [:]
        guard pathData.count >= 2 else { return underGaps }
        for i in 0..<pathData.count {
            for j in (i + 1)..<pathData.count {
                for pt in findIntersections(pathData[i].samples, pathData[j].samples) {
                    underGaps[i, default: []].append(pt)
                }
            }
        }
        return underGaps
    }

    // Builds the routed path (plus everything derived from it) for every
    // primary connection, in scaled world space.
    private func buildPathData(
        connections: [NodeConnection], nodes: [StoryNode],
        assignments: [UUID: PortAssignment], xform: CGAffineTransform
    ) -> [ConnPathData] {
        var allPaths: [ConnPathData] = []
        for (conn, reverse) in primaryConnections(connections) {
            guard let pa = assignments[conn.id] else { continue }
            let excludeIDs: Set<UUID> = [conn.fromNodeID, conn.toNodeID]
            let (canvasPath, canvasApproach) = routedPath(
                rawFrom: pa.from, rawTo: pa.to,
                exitPort: pa.exitPort, entryPort: pa.entryPort,
                excludeIDs: excludeIDs, nodes: nodes
            )
            let path = canvasPath.applying(xform)
            let tipWorld = CGPoint(x: pa.to.x + pa.entryPort.dx * routingBuffer,
                                  y: pa.to.y + pa.entryPort.dy * routingBuffer)
            let tip      = tipWorld.applying(xform)
            let approach = canvasApproach.applying(xform)
            let color: Color = conn.isOrphaned
                ? .red
                : pastelColors[conn.colorIndex % pastelColors.count]

            var reverseTip: CGPoint? = nil
            var reverseApproach: CGPoint? = nil
            if reverse != nil {
                let fromTipWorld = CGPoint(x: pa.from.x + pa.exitPort.dx * routingBuffer,
                                           y: pa.from.y + pa.exitPort.dy * routingBuffer)
                let fromApproachWorld = CGPoint(x: fromTipWorld.x + pa.exitPort.dx * curveStrength,
                                                y: fromTipWorld.y + pa.exitPort.dy * curveStrength)
                reverseTip      = fromTipWorld.applying(xform)
                reverseApproach = fromApproachWorld.applying(xform)
            }

            allPaths.append(ConnPathData(
                id: conn.id, reverseID: reverse?.id, path: path, color: color,
                approach: approach, tip: tip, samples: samplePath(path),
                reverseTip: reverseTip, reverseApproach: reverseApproach
            ))
        }
        return allPaths
    }

    // MARK: - Code-word labels

    @ViewBuilder
    private func codeLabels(pathData: [ConnPathData], selectedID: UUID?, offset: CGSize) -> some View {
        ForEach(pathData, id: \.id) { pd in
            let mid = pd.samples[pd.samples.count / 2]
            ConnectionCodeBox(
                code: codeBinding(for: pd.id),
                midpoint: CGPoint(x: mid.x + offset.width, y: mid.y + offset.height),
                isSelected: selectedID == pd.id
            )
        }
    }

    private func codeBinding(for connectionID: UUID) -> Binding<String> {
        Binding(
            get: { vm.connections.first(where: { $0.id == connectionID })?.code ?? "" },
            set: { newValue in
                guard let idx = vm.connections.firstIndex(where: { $0.id == connectionID }) else { return }
                vm.connections[idx].code = newValue
            }
        )
    }

    // MARK: - Endpoint handles

    @ViewBuilder
    private func endpointHandles(
        connections: [NodeConnection],
        nodes: [StoryNode],
        assignments: [UUID: PortAssignment],
        selectedID: UUID?,
        offset: CGSize,
        scale: CGFloat
    ) -> some View {
        if let selID = selectedID,
           let conn = connections.first(where: { $0.id == selID && !$0.isOrphaned }),
           let pa   = assignments[selID]
        {
            let exitPt  = CGPoint(x: pa.from.x * scale + offset.width,
                                   y: pa.from.y * scale + offset.height)
            let entryPt = CGPoint(x: pa.to.x   * scale + offset.width,
                                   y: pa.to.y   * scale + offset.height)

            if let src = nodes.first(where: { $0.id == conn.fromNodeID }) {
                portHandle(at: exitPt, tint: .orange,
                           label: "Drag to change which side the line exits from") { screenPos in
                    let wp = CGPoint(x: (screenPos.x - offset.width)  / scale,
                                     y: (screenPos.y - offset.height) / scale)
                    vm.setConnectionExitPort(conn.id, port: nearestPort(to: wp, on: src).rawString)
                }
            }

            if let dst = nodes.first(where: { $0.id == conn.toNodeID }) {
                portHandle(at: entryPt, tint: Color(red: 0.25, green: 0.60, blue: 0.95),
                           label: "Drag to change which side the line enters from") { screenPos in
                    let wp = CGPoint(x: (screenPos.x - offset.width)  / scale,
                                     y: (screenPos.y - offset.height) / scale)
                    vm.setConnectionEntryPort(conn.id, port: nearestPort(to: wp, on: dst).rawString)
                }
            }
        }
    }

    @ViewBuilder
    private func portHandle(at position: CGPoint, tint: Color, label: String,
                             onDrag: @escaping (CGPoint) -> Void) -> some View {
        Circle()
            .fill(tint)
            .frame(width: 16, height: 16)
            .overlay(Circle().strokeBorder(.white, lineWidth: 2.5))
            .shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: 1)
            .position(position)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        onDrag(CGPoint(x: position.x + v.translation.width,
                                       y: position.y + v.translation.height))
                    }
            )
            .onHover { h in if h { NSCursor.openHand.push() } else { NSCursor.pop() } }
            .help(label)
    }

    private func nearestPort(to worldPos: CGPoint, on node: StoryNode) -> Port {
        Port.allCases.min(by: { a, b in
            let pa = a.portCenter(of: node)
            let pb = b.portCenter(of: node)
            return hypot(pa.x - worldPos.x, pa.y - worldPos.y)
                 < hypot(pb.x - worldPos.x, pb.y - worldPos.y)
        })!
    }

    // MARK: - Path sampling & intersection detection

    private func samplePath(_ path: Path) -> [CGPoint] {
        var result: [CGPoint] = []
        var current = CGPoint.zero
        path.cgPath.applyWithBlock { ptr in
            let elem = ptr.pointee
            switch elem.type {
            case .moveToPoint:
                current = elem.points[0]
            case .addLineToPoint:
                let end = elem.points[0]
                for k in 0..<10 {
                    let t = CGFloat(k) / 10
                    result.append(CGPoint(x: current.x + t * (end.x - current.x),
                                          y: current.y + t * (end.y - current.y)))
                }
                current = end
            case .addCurveToPoint:
                let cp1 = elem.points[0], cp2 = elem.points[1], end = elem.points[2]
                for k in 0..<20 {
                    let t = CGFloat(k) / 20, mt = 1 - t
                    result.append(CGPoint(
                        x: mt*mt*mt*current.x + 3*mt*mt*t*cp1.x + 3*mt*t*t*cp2.x + t*t*t*end.x,
                        y: mt*mt*mt*current.y + 3*mt*mt*t*cp1.y + 3*mt*t*t*cp2.y + t*t*t*end.y
                    ))
                }
                current = end
            default: break
            }
        }
        result.append(current)
        return result
    }

    private func findIntersections(_ a: [CGPoint], _ b: [CGPoint]) -> [CGPoint] {
        var result: [CGPoint] = []
        for i in 0..<(a.count - 1) {
            for j in 0..<(b.count - 1) {
                guard let pt = segmentIntersect(a[i], a[i+1], b[j], b[j+1]) else { continue }
                if !result.contains(where: { hypot($0.x - pt.x, $0.y - pt.y) < 20 }) {
                    result.append(pt)
                }
            }
        }
        return result
    }

    private func segmentIntersect(_ p1: CGPoint, _ p2: CGPoint,
                                   _ p3: CGPoint, _ p4: CGPoint) -> CGPoint? {
        let dx1 = p2.x - p1.x, dy1 = p2.y - p1.y
        let dx2 = p4.x - p3.x, dy2 = p4.y - p3.y
        let denom = dx1 * dy2 - dy1 * dx2
        guard abs(denom) > 1e-6 else { return nil }
        let t = ((p3.x - p1.x) * dy2 - (p3.y - p1.y) * dx2) / denom
        let u = ((p3.x - p1.x) * dy1 - (p3.y - p1.y) * dx1) / denom
        guard t > 0.01 && t < 0.99 && u > 0.01 && u < 0.99 else { return nil }
        return CGPoint(x: p1.x + t * dx1, y: p1.y + t * dy1)
    }

    // MARK: - Routing

    // Builds a bezier that departs in the exit-port direction and arrives in the
    // entry-port direction. Every candidate route is verified against every node
    // on the canvas (not just the ones it was specifically routed around) and
    // re-tried with a wider berth until a fully clear path is found.
    private func routedPath(rawFrom: CGPoint, rawTo: CGPoint,
                             exitPort: Port, entryPort: Port,
                             excludeIDs: Set<UUID>,
                             nodes: [StoryNode]) -> (path: Path, approach: CGPoint) {
        let buf   = routingBuffer
        let start = CGPoint(x: rawFrom.x + exitPort.dx  * buf,
                            y: rawFrom.y + exitPort.dy  * buf)
        let end   = CGPoint(x: rawTo.x   + entryPort.dx * buf,
                            y: rawTo.y   + entryPort.dy * buf)
        let cp1   = CGPoint(x: start.x + exitPort.dx  * curveStrength,
                            y: start.y + exitPort.dy  * curveStrength)
        let cp2   = CGPoint(x: end.x   + entryPort.dx * curveStrength,
                            y: end.y   + entryPort.dy * curveStrength)

        // Bottom→top inverted: source exit is at or below target entry — the direct
        // curve would double back on itself, so start from the side-wrap route.
        let isInverted = exitPort == .bottom && entryPort == .top && start.y >= end.y - buf
        let primary: (path: Path, approach: CGPoint) = isInverted
            ? sideRoutedPath(start: start, end: end, excludeIDs: excludeIDs, nodes: nodes)
            : (directPath(from: start, to: end, cp1: cp1, cp2: cp2), cp2)

        if !pathCrosses(primary.path, excludeIDs: excludeIDs, nodes: nodes, buffer: buf) {
            return primary
        }

        // The straightforward route hit something — detour around whatever it
        // crossed, escalating the clearance margin until nothing is left crossed.
        let hitRects = nodes.compactMap { node -> CGRect? in
            guard !excludeIDs.contains(node.id) else { return nil }
            let inflated = node.rect.insetBy(dx: -buf, dy: -buf)
            return samplePath(primary.path).contains { inflated.contains($0) } ? inflated : nil
        }
        guard !hitRects.isEmpty else { return primary }
        let blockRect = hitRects.dropFirst().reduce(hitRects[0]) { $0.union($1) }

        if let cleared = clearedDetour(start: start, end: end,
                                        exitPort: exitPort, entryPort: entryPort,
                                        blockRect: blockRect, excludeIDs: excludeIDs,
                                        nodes: nodes, buf: buf) {
            return cleared
        }
        return primary  // best effort — nothing fully clear was found
    }

    private func directPath(from: CGPoint, to: CGPoint, cp1: CGPoint, cp2: CGPoint) -> Path {
        var path = Path()
        path.move(to: from)
        path.addCurve(to: to, control1: cp1, control2: cp2)
        return path
    }

    // Routes around the right side of both nodes for the inverted bottom→top case.
    private func sideRoutedPath(start: CGPoint, end: CGPoint,
                                excludeIDs: Set<UUID>, nodes: [StoryNode]) -> (path: Path, approach: CGPoint) {
        let excluded  = nodes.filter { excludeIDs.contains($0.id) }
        let rightEdge = (excluded.map { $0.position.x + nodeWidth }.max() ?? start.x) + sideMargin
        let allRight  = (nodes.map    { $0.position.x + nodeWidth }.max() ?? start.x) + sideMargin
        return sideRoutedPath(start: start, end: end, sideX: max(rightEdge, allRight))
    }

    private func sideRoutedPath(start: CGPoint, end: CGPoint, sideX: CGFloat) -> (path: Path, approach: CGPoint) {
        let wp1   = CGPoint(x: sideX, y: start.y)
        let wp2   = CGPoint(x: sideX, y: end.y)
        let dy    = wp1.y - wp2.y
        let s1cp1 = CGPoint(x: start.x + (sideX - start.x) * 0.4, y: start.y + 8)
        let s1cp2 = CGPoint(x: sideX - 10, y: start.y)
        let s2cp1 = CGPoint(x: sideX, y: wp1.y - dy * 0.33)
        let s2cp2 = CGPoint(x: sideX, y: wp2.y + dy * 0.33)
        let s3cp1 = CGPoint(x: sideX - 10, y: end.y)
        let s3cp2 = CGPoint(x: end.x + (sideX - end.x) * 0.4, y: end.y - 8)

        var path = Path()
        path.move(to: start)
        path.addCurve(to: wp1, control1: s1cp1, control2: s1cp2)
        path.addCurve(to: wp2, control1: s2cp1, control2: s2cp2)
        path.addCurve(to: end, control1: s3cp1, control2: s3cp2)
        return (path, s3cp2)
    }

    // Tries waypoints around all four sides of the blocking rect, escalating the
    // clearance margin, until a two-segment route avoids every node on the canvas.
    // Falls back to a three-segment sidestep (go sideways clear of the obstacle's
    // full column, travel down the cleared corridor, then come back in) because
    // an obstacle sitting directly in line between start and end can't be routed
    // around by a single bent curve — its departure/arrival tangents are locked
    // to the port directions, so the curve hugs that line before it can bend and
    // still clips the obstacle no matter how far out the waypoint is.
    private func clearedDetour(start: CGPoint, end: CGPoint,
                                exitPort: Port, entryPort: Port,
                                blockRect: CGRect, excludeIDs: Set<UUID>,
                                nodes: [StoryNode], buf: CGFloat) -> (path: Path, approach: CGPoint)? {
        let midX = (start.x + end.x) / 2
        let midY = (start.y + end.y) / 2
        for tier in 1...4 {
            let margin = sideMargin * CGFloat(tier)
            let candidates: [CGPoint] = [
                CGPoint(x: midX,                    y: blockRect.minY - margin),
                CGPoint(x: midX,                    y: blockRect.maxY + margin),
                CGPoint(x: blockRect.minX - margin, y: midY),
                CGPoint(x: blockRect.maxX + margin, y: midY),
            ].sorted {
                ptDist($0, start) + ptDist($0, end) < ptDist($1, start) + ptDist($1, end)
            }
            for wp in candidates {
                let (path, approach) = twoSegmentPath(start: start, end: end, waypoint: wp,
                                                       exitPort: exitPort, entryPort: entryPort)
                if !pathCrosses(path, excludeIDs: excludeIDs, nodes: nodes, buffer: buf) {
                    return (path, approach)
                }
            }
        }
        for tier in 1...4 {
            let margin = sideMargin * CGFloat(tier)
            let sideXs = [blockRect.minX - margin, blockRect.maxX + margin]
                .sorted { abs($0 - midX) < abs($1 - midX) }
            for sideX in sideXs {
                let (path, approach) = sideRoutedPath(start: start, end: end, sideX: sideX)
                if !pathCrosses(path, excludeIDs: excludeIDs, nodes: nodes, buffer: buf) {
                    return (path, approach)
                }
            }
        }
        return nil
    }

    // Two-segment bezier through an intermediate waypoint.
    private func twoSegmentPath(start: CGPoint, end: CGPoint, waypoint: CGPoint,
                                 exitPort: Port, entryPort: Port) -> (path: Path, approach: CGPoint) {
        let cs   = curveStrength
        let d1x  = waypoint.x - start.x,   d1y = waypoint.y - start.y
        let len1 = max(1, hypot(d1x, d1y))
        let d2x  = end.x - waypoint.x,     d2y = end.y - waypoint.y
        let len2 = max(1, hypot(d2x, d2y))

        let cp1a = CGPoint(x: start.x    + exitPort.dx  * min(cs, len1 * 0.5),
                           y: start.y    + exitPort.dy  * min(cs, len1 * 0.5))
        let cp2a = CGPoint(x: waypoint.x - d1x / len1  * min(cs * 0.4, len1 * 0.3),
                           y: waypoint.y - d1y / len1  * min(cs * 0.4, len1 * 0.3))
        let cp1b = CGPoint(x: waypoint.x + d2x / len2  * min(cs * 0.4, len2 * 0.3),
                           y: waypoint.y + d2y / len2  * min(cs * 0.4, len2 * 0.3))
        let cp2b = CGPoint(x: end.x      + entryPort.dx * min(cs, len2 * 0.5),
                           y: end.y      + entryPort.dy * min(cs, len2 * 0.5))

        var path = Path()
        path.move(to: start)
        path.addCurve(to: waypoint, control1: cp1a, control2: cp2a)
        path.addCurve(to: end,      control1: cp1b, control2: cp2b)
        return (path, cp2b)
    }

    private func ptDist(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(b.x - a.x, b.y - a.y) }

    // Samples the path and checks whether it passes through any node other than
    // the connection's own source/target.
    private func pathCrosses(_ path: Path, excludeIDs: Set<UUID>,
                              nodes: [StoryNode], buffer: CGFloat) -> Bool {
        let samples = samplePath(path)
        return nodes.contains { node in
            guard !excludeIDs.contains(node.id) else { return false }
            let inflated = node.rect.insetBy(dx: -buffer, dy: -buffer)
            return samples.contains { inflated.contains($0) }
        }
    }

    // MARK: - Arrow head

    private func drawArrowHead(ctx: GraphicsContext, tip: CGPoint, approach: CGPoint, color: Color) {
        let angle    = atan2(tip.y - approach.y, tip.x - approach.x)
        let len: CGFloat    = 10
        let spread: CGFloat = .pi / 6
        var arrow = Path()
        arrow.move(to: tip)
        arrow.addLine(to: CGPoint(x: tip.x - len * cos(angle - spread),
                                  y: tip.y - len * sin(angle - spread)))
        arrow.move(to: tip)
        arrow.addLine(to: CGPoint(x: tip.x - len * cos(angle + spread),
                                  y: tip.y - len * sin(angle + spread)))
        ctx.stroke(arrow, with: .color(color),
                   style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }
}

// MARK: - Hit detection

// Invisible wide strokes placed BEFORE node cards so node taps take priority.
struct ConnectionHitLayer: View {
    var vm: StoryViewModel
    var canvasOffset: CGSize
    var dragOffsets: [UUID: CGSize] = [:]
    var canvasScale: CGFloat = 1.0

    var body: some View {
        let connections = vm.connections
        let nodes       = vm.nodes
        let assignments = computePortAssignments(
            connections: connections, nodes: nodes,
            dragOffsets: dragOffsets, canvasScale: canvasScale
        )
        ForEach(primaryConnections(connections), id: \.primary.id) { pair in
            if let pa = assignments[pair.primary.id] {
                ConnectionHitPath(conn: pair.primary, portAssignment: pa,
                                  canvasOffset: canvasOffset, canvasScale: canvasScale, vm: vm)
            }
        }
    }
}

private struct ConnectionHitPath: View {
    let conn:           NodeConnection
    let portAssignment: PortAssignment
    let canvasOffset:   CGSize
    let canvasScale:    CGFloat
    var vm:             StoryViewModel

    var body: some View {
        let xform = CGAffineTransform(a: canvasScale, b: 0, c: 0, d: canvasScale,
                                      tx: canvasOffset.width, ty: canvasOffset.height)
        let from  = portAssignment.from.applying(xform)
        let to    = portAssignment.to.applying(xform)
        let ep    = portAssignment.exitPort
        let np    = portAssignment.entryPort
        let cs    = curveStrength * canvasScale
        let cp1   = CGPoint(x: from.x + ep.dx * cs, y: from.y + ep.dy * cs)
        let cp2   = CGPoint(x: to.x   + np.dx * cs, y: to.y   + np.dy * cs)

        let currentEntry: Port = conn.entryPortOverride.flatMap { Port($0) } ?? .top
        let currentExit:  Port = conn.exitPortOverride.flatMap  { Port($0) } ?? portAssignment.exitPort

        Path { p in
            p.move(to: from)
            p.addCurve(to: to, control1: cp1, control2: cp2)
        }
        .stroke(Color.primary.opacity(0.001), lineWidth: 20)
        .onTapGesture {
            vm.selectedConnectionID = conn.id
            vm.selectedNodeID       = nil
            vm.selectedNodeIDs      = []
        }
        .contextMenu {
            Text("Entry Side")
            Divider()
            ForEach([Port.top, .bottom, .left, .right], id: \.rawString) { port in
                Button {
                    vm.setConnectionEntryPort(conn.id, port: port.rawString)
                } label: {
                    if currentEntry == port {
                        Label(port.displayName, systemImage: "checkmark")
                    } else {
                        Text(port.displayName)
                    }
                }
            }
            if conn.entryPortOverride != nil {
                Button("Reset Entry to Default") {
                    vm.setConnectionEntryPort(conn.id, port: nil)
                }
            }
            Divider()
            Text("Exit Side")
            Divider()
            ForEach([Port.top, .bottom, .left, .right], id: \.rawString) { port in
                Button {
                    vm.setConnectionExitPort(conn.id, port: port.rawString)
                } label: {
                    if currentExit == port {
                        Label(port.displayName, systemImage: "checkmark")
                    } else {
                        Text(port.displayName)
                    }
                }
            }
            if conn.exitPortOverride != nil {
                Button("Reset Exit to Default") {
                    vm.setConnectionExitPort(conn.id, port: nil)
                }
            }
        }
    }
}

// Shown once a connection is selected or already carries a code; stays on
// screen while non-empty so the code stays readable without clicking back
// into the line.
private struct ConnectionCodeBox: View {
    @Binding var code: String
    let midpoint: CGPoint
    let isSelected: Bool

    @FocusState private var isFocused: Bool

    private var isVisible: Bool { !code.isEmpty || isSelected || isFocused }

    var body: some View {
        if isVisible {
            TextField("Code", text: $code)
                .textFieldStyle(.plain)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .multilineTextAlignment(.center)
                .focused($isFocused)
                .fixedSize()
                .frame(minWidth: 26)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color(nsColor: .windowBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
                )
                .position(midpoint)
        }
    }
}
