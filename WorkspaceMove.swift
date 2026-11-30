import AppKit
import ApplicationServices

enum WorkspaceMove {
    enum Destination {
        case reorder(Direction)
        case display(Direction)
    }

    private struct SpaceBar {
        let displayID: CGDirectDisplayID
        let tiles: [CGRect]
    }

    private static var moving = false
    private static var session: Timer?
    private(set) static var isArranging = false

    static func beginArrangement() {
        guard AXIsProcessTrusted(), session == nil else { return }
        let missionControl = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
        let started = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: 0.35, repeats: true) { timer in
            let open = !displayGroups().groups.isEmpty
            if open {
                isArranging = true
            } else if !moving && (isArranging || ProcessInfo.processInfo.systemUptime - started > 3) {
                isArranging = false
                timer.invalidate()
                session = nil
            }
        }
        session = timer
        RunLoop.main.add(timer, forMode: .common)
        NSWorkspace.shared.open(missionControl)
    }

    static func perform(_ destination: Destination) {
        guard isArranging, !moving,
              !CGEventSource.buttonState(.combinedSessionState, button: .left),
              let pointer = CGEvent(source: nil)?.location,
              let displayID = display(containing: pointer),
              let source = spaceBar(on: displayID),
              let index = source.tiles.firstIndex(where: { $0.contains(pointer) })
        else { return }

        let tile = source.tiles[index]
        let start = CGPoint(x: tile.midX, y: tile.minY + tile.height * 0.4)
        switch destination {
        case .reorder(let direction):
            guard let end = reorderPoint(tiles: source.tiles, index: index, direction: direction) else { return }
            drag(from: start, to: end)
        case .display(let direction):
            // Keep the last Space on a display and let Mission Control enforce its native rules.
            guard NSScreen.screensHaveSeparateSpaces, source.tiles.count > 1,
                  let target = neighboringMonitor(from: source.displayID, toward: direction),
                  let targetBar = spaceBar(on: target),
                  let last = targetBar.tiles.last
            else { return }
            drag(from: start, to: insertionPoint(in: last, after: true), into: target)
        }
    }

    static func reorderPoint(tiles: [CGRect], index: Int, direction: Direction) -> CGPoint? {
        guard tiles.indices.contains(index) else { return nil }
        switch direction {
        case .left where index > 0:
            return insertionPoint(in: tiles[index - 1], after: false)
        case .right where index < tiles.count - 1:
            return insertionPoint(in: tiles[index + 1], after: true)
        default:
            return nil
        }
    }

    private static func insertionPoint(in tile: CGRect, after: Bool) -> CGPoint {
        let inset = min(6, tile.width / 8)
        return CGPoint(x: after ? tile.maxX - inset : tile.minX + inset,
                       y: tile.minY + tile.height * 0.4)
    }

    private static func attribute<T>(_ name: String, of element: AXUIElement) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? T
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        attribute(kAXChildrenAttribute, of: element) ?? []
    }

    private static func child(_ identifier: String, of element: AXUIElement) -> AXUIElement? {
        children(of: element).first { attribute(kAXIdentifierAttribute, of: $0) == identifier }
    }

    private static func displayGroups() -> (groups: [AXUIElement], centeredTiles: Bool) {
        // Mission Control lives in WindowManager from macOS 27 and in Dock on earlier versions.
        for (bundleID, centered) in [("com.apple.WindowManager", true), ("com.apple.dock", false)] {
            guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .first?.processIdentifier else { continue }
            let application = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(application, 0.12)
            guard let root = centered ? application : child("mc", of: application) else { continue }
            let groups = children(of: root).filter {
                let identifier: String? = attribute(kAXIdentifierAttribute, of: $0)
                return identifier == "mc.display"
            }
            if !groups.isEmpty { return (groups, centered) }
        }
        return ([], false)
    }

    private static func spaceBar(on displayID: CGDirectDisplayID) -> SpaceBar? {
        let snapshot = displayGroups()
        guard let group = snapshot.groups.first(where: {
            let id: NSNumber? = attribute("AXDisplayID", of: $0)
            return id?.uint32Value == displayID
        }),
            let bar = child("mc.spaces", of: group),
            let list = child("mc.spaces.list", of: bar)
        else { return nil }

        let elements = children(of: list)
        let tiles = elements.compactMap { tileFrame($0, centered: snapshot.centeredTiles, on: displayID) }
        guard !tiles.isEmpty, tiles.count == elements.count else { return nil }
        return SpaceBar(displayID: displayID, tiles: tiles.sorted { $0.midX < $1.midX })
    }

    private static func tileFrame(_ element: AXUIElement, centered: Bool, on displayID: CGDirectDisplayID) -> CGRect? {
        guard let position: AXValue = attribute(kAXPositionAttribute, of: element),
              let size: AXValue = attribute(kAXSizeAttribute, of: element)
        else { return nil }
        var point = CGPoint.zero
        var dimensions = CGSize.zero
        guard AXValueGetValue(position, .cgPoint, &point),
              AXValueGetValue(size, .cgSize, &dimensions),
              dimensions.width.isFinite, dimensions.height.isFinite,
              dimensions.width > 0, dimensions.height > 0,
              point.x.isFinite, point.y.isFinite
        else { return nil }
        if centered {
            point.x -= dimensions.width / 2
            point.y -= dimensions.height / 2
        }
        let frame = CGRect(origin: point, size: dimensions)
        let center = CGPoint(x: frame.midX, y: frame.midY)
        guard display(containing: center) == displayID else { return nil }
        return frame
    }

    private static func drag(from start: CGPoint, to end: CGPoint, into displayID: CGDirectDisplayID? = nil) {
        guard let source = CGEventSource(stateID: .privateState),
              let down = mouse(.leftMouseDown, at: start, source: source),
              let up = mouse(.leftMouseUp, at: end, source: source)
        else { return }
        moving = true
        down.post(tap: .cghidEventTap)
        dragSegment(from: start, to: end, source: source)
        DispatchQueue.main.asyncAfter(deadline: .now() + (displayID == nil ? 0.4 : 0.6)) {
            // The destination bar can expand when the drag crosses onto its display.
            if let displayID, let last = spaceBar(on: displayID)?.tiles.last {
                let updated = insertionPoint(in: last, after: true)
                mouse(.leftMouseDragged, at: updated, source: source)?.post(tap: .cghidEventTap)
                up.location = updated
            }
            up.post(tap: .cghidEventTap)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { moving = false }
        }
    }

    private static func dragSegment(from start: CGPoint, to end: CGPoint, source: CGEventSource) {
        for step in 1...16 {
            let fraction = Double(step) / 16
            let point = CGPoint(x: start.x + (end.x - start.x) * fraction,
                                y: start.y + (end.y - start.y) * fraction)
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(step) * 0.02) {
                mouse(.leftMouseDragged, at: point, source: source)?.post(tap: .cghidEventTap)
            }
        }
    }

    private static func mouse(_ type: CGEventType, at point: CGPoint, source: CGEventSource) -> CGEvent? {
        let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
        event?.flags = []
        event?.setIntegerValueField(.mouseEventClickState, value: 1)
        return event
    }
}
