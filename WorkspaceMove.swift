import AppKit
import ApplicationServices
import Carbon
import Darwin

@_silgen_name("SuperNavPostSpaceGesture")
private func postSpaceGesture(_ direction: Int32) -> Int32

enum WorkspaceMove {
    private struct Space: Equatable {
        let id: UInt64
        let type: Int

        init?(_ entry: [String: Any]) {
            guard let id = entry["ManagedSpaceID"] as? UInt64,
                  let type = entry["type"] as? Int else { return nil }
            self.id = id
            self.type = type
        }

        var isFullscreen: Bool { type == 4 }
    }

    private struct DisplaySpaces {
        let identifier: String
        let spaces: [Space]
        let active: Space

        init?(_ entry: [String: Any]) {
            guard let identifier = entry["Display Identifier"] as? String,
                  let entries = entry["Spaces"] as? [[String: Any]],
                  let current = entry["Current Space"] as? [String: Any],
                  let active = Space(current) else { return nil }
            let spaces = entries.compactMap(Space.init)
            guard spaces.count == entries.count, spaces.contains(active) else { return nil }
            self.identifier = identifier
            self.spaces = spaces
            self.active = active
        }
    }

    private struct SkyLight {
        typealias Connection = @convention(c) () -> Int32
        typealias CopySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?
        typealias MoveSpace = @convention(c) (Int32, UInt64, CFString, UInt32) -> Int32

        typealias CopyWindowSpaces = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?
        typealias FocusWindow = @convention(c) (UnsafeRawPointer, UInt32, UInt32) -> Int32
        typealias ProcessNumber = @convention(c) (Int32, UnsafeMutableRawPointer) -> Int32

        let connection: Int32
        let copySpaces: CopySpaces
        let moveSpace: MoveSpace
        private let copyWindowSpaces: CopyWindowSpaces?
        private let focusWindow: FocusWindow?
        private let processNumber: ProcessNumber?

        init?() {
            // Resolve unsupported symbols at runtime so the other shortcuts can still run.
            guard let framework = dlopen(
                "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY
            ) else { return nil }
            guard let main = dlsym(framework, "SLSMainConnectionID"),
                  let copy = dlsym(framework, "SLSCopyManagedDisplaySpaces"),
                  let move = dlsym(framework, "CGSMoveManagedSpaceToDisplayIndex") else {
                dlclose(framework)
                return nil
            }
            connection = unsafeBitCast(main, to: Connection.self)()
            copySpaces = unsafeBitCast(copy, to: CopySpaces.self)
            moveSpace = unsafeBitCast(move, to: MoveSpace.self)
            copyWindowSpaces = dlsym(framework, "SLSCopySpacesForWindows")
                .map { unsafeBitCast($0, to: CopyWindowSpaces.self) }
            focusWindow = dlsym(framework, "_SLPSSetFrontProcessWithOptions")
                .map { unsafeBitCast($0, to: FocusWindow.self) }
            let services = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY)
            processNumber = dlsym(services, "GetProcessForPID")
                .map { unsafeBitCast($0, to: ProcessNumber.self) }
        }

        func contains(_ window: Window, in space: Space) -> Bool {
            let ids = [NSNumber(value: window.id)] as CFArray
            let memberships = copyWindowSpaces?(connection, 7, ids)?.takeRetainedValue() as? [NSNumber] ?? []
            return memberships.contains { $0.uint64Value == space.id }
        }

        func window(in space: Space, preferring focused: Window?) -> Window? {
            guard copyWindowSpaces != nil, focusWindow != nil, processNumber != nil else { return nil }
            if let focused, contains(focused, in: space) { return focused }
            return visibleWindows(onScreenOnly: false).first { contains($0, in: space) }
        }

        func bringForward(_ window: Window) -> Bool {
            guard let processNumber, let focusWindow else { return false }
            var process = ProcessSerialNumber()
            guard withUnsafeMutablePointer(to: &process, { processNumber(window.pid, $0) }) == noErr else { return false }
            // Window-specific, user-initiated activation follows the window across Spaces.
            return withUnsafePointer(to: &process) { focusWindow($0, window.id, 0x200) } == noErr
        }

        func displays() -> [DisplaySpaces] {
            let entries = copySpaces(connection)?.takeRetainedValue() as? [[String: Any]] ?? []
            return entries.compactMap(DisplaySpaces.init)
        }
    }

    private static let skyLight = SkyLight()
    static var isAvailable: Bool { skyLight != nil }

    enum Destination {
        case slot(Direction)
        case monitor(Direction)
    }

    private static var followingTransfer = false

    private enum BarSelection {
        case closed
        case unavailable
        case selected(index: Int, count: Int)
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

    private static func barList(on displayID: CGDirectDisplayID) -> (open: Bool, list: AXUIElement?) {
        for (bundleID, rootIsApplication) in [("com.apple.WindowManager", true), ("com.apple.dock", false)] {
            guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .first?.processIdentifier else { continue }
            let host = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(host, 0.08)
            guard let root = rootIsApplication ? host : child("mc", of: host) else { continue }
            let groups = children(of: root).filter {
                attribute(kAXIdentifierAttribute, of: $0) as String? == "mc.display"
            }
            guard !groups.isEmpty else { continue }
            guard let group = groups.first(where: {
                let id: NSNumber? = attribute("AXDisplayID", of: $0)
                return id?.uint32Value == displayID
            }), let bar = child("mc.spaces", of: group) else { return (true, nil) }
            return (true, child("mc.spaces.list", of: bar))
        }
        return (false, nil)
    }

    private static func barSelection(on displayID: CGDirectDisplayID) -> BarSelection {
        let bar = barList(on: displayID)
        guard bar.open else { return .closed }
        guard let list = bar.list,
              let selected: [AXUIElement] = attribute(kAXSelectedChildrenAttribute, of: list),
              selected.count == 1 else { return .unavailable }
        let tiles = children(of: list)
        guard let index = tiles.firstIndex(where: { CFEqual($0, selected[0]) }) else { return .unavailable }
        return .selected(index: index, count: tiles.count)
    }

    private static func spaces(on displayID: CGDirectDisplayID, in displays: [DisplaySpaces]) -> DisplaySpaces? {
        let identifier = ScreenLayout.uuid(of: displayID)?.lowercased()
        return displays.first { $0.identifier.lowercased() == identifier }
    }

    static func perform(_ destination: Destination) {
        guard let skyLight, !followingTransfer, let pointerDisplay = currentMonitor() else { return }
        let selection = barSelection(on: pointerDisplay)
        let displayID: CGDirectDisplayID
        switch selection {
        case .unavailable:
            log.notice("workspace move could not identify the Spaces bar selection")
            return
        case .selected:
            displayID = pointerDisplay
        case .closed:
            let focusDisplay = focusedWindow(in: visibleWindows()).flatMap { display(containing: $0.center) }
            displayID = focusDisplay ?? pointerDisplay
        }
        let displays = skyLight.displays()
        guard let source = spaces(on: displayID, in: displays)
            ?? displays.first(where: { $0.identifier == "Main" }) else { return }

        let index: Int
        switch selection {
        case .unavailable: return
        case let .selected(selected, count):
            guard count == source.spaces.count, source.spaces.indices.contains(selected) else {
                log.notice("workspace move could not match Spaces bar tiles to the display")
                return
            }
            index = selected
        case .closed:
            guard source.active.isFullscreen,
                  let active = source.spaces.firstIndex(of: source.active) else { return }
            index = active
        }
        switch destination {
        case .slot(let direction):
            reorder(source, index: index, direction: direction, selection: selection, displayID: displayID, skyLight: skyLight)
        case .monitor(let direction):
            guard source.spaces.count > 1,
                  let targetDisplay = neighboringMonitor(from: displayID, toward: direction),
                  let target = spaces(on: targetDisplay, in: displays) else { return }
            transfer(source.spaces[index], from: source, to: target, displayID: targetDisplay,
                     selection: selection, skyLight: skyLight)
        }
    }

    private static func reorder(_ source: DisplaySpaces, index: Int, direction: Direction,
                                selection: BarSelection, displayID: CGDirectDisplayID, skyLight: SkyLight) {
        let target = index + (direction == .left ? -1 : 1)
        guard source.spaces.indices.contains(target) else {
            log.notice("workspace move reached the display edge")
            return
        }

        let result = skyLight.moveSpace(skyLight.connection, source.spaces[index].id, source.identifier as CFString, UInt32(target))
        guard result == 0 else {
            log.error("workspace move failed with result \(result, privacy: .public)")
            return
        }

        var expected = source.spaces
        expected.swapAt(index, target)
        let updated = skyLight.displays().first { $0.identifier == source.identifier }
        if updated?.spaces == expected && updated?.active == source.active {
            log.notice("workspace moved from slot \(index + 1, privacy: .public) to \(target + 1, privacy: .public); active workspace retained")
            if case .selected = selection {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    if case let .selected(selected, _) = barSelection(on: displayID) {
                        log.notice("workspace move Spaces bar selection is now slot \(selected + 1, privacy: .public)")
                    } else {
                        log.notice("workspace move could not read the updated Spaces bar selection")
                    }
                }
            }
        } else {
            log.error("workspace move could not be confirmed")
        }
    }

    private static func transfer(_ space: Space, from source: DisplaySpaces, to destination: DisplaySpaces,
                                 displayID: CGDirectDisplayID, selection: BarSelection, skyLight: SkyLight) {
        guard let current = destination.spaces.firstIndex(of: destination.active) else { return }
        let focused = focusedWindow(in: visibleWindows())
        let window = skyLight.window(in: space, preferring: focused)
        if case .closed = selection {
            if #available(macOS 27, *) {
                guard CGPreflightPostEventAccess() else {
                    log.error("workspace transfer needs Accessibility permission for the focus handoff")
                    return
                }
            } else if window == nil {
                log.error("workspace transfer could not identify a window to focus on the destination")
                return
            }
        }
        let target = current + 1
        let result = skyLight.moveSpace(skyLight.connection, space.id, destination.identifier as CFString, UInt32(target))
        guard result == 0 else {
            log.error("workspace transfer failed with result \(result, privacy: .public)")
            return
        }
        followingTransfer = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let displays = skyLight.displays()
            guard let updated = displays.first(where: { $0.identifier == destination.identifier }),
                  updated.spaces.indices.contains(target), updated.spaces[target] == space,
                  displays.first(where: { $0.identifier == source.identifier })?.spaces.contains(space) == false,
                  CGWarpMouseCursorPosition(center(of: displayID)) == .success else {
                followingTransfer = false
                log.error("workspace transfer could not be confirmed")
                return
            }
            CGAssociateMouseAndMouseCursorPosition(1)

            if case .selected = selection, let list = barList(on: displayID).list {
                let tiles = children(of: list)
                if tiles.count == updated.spaces.count {
                    _ = AXUIElementPerformAction(tiles[target], kAXPressAction as CFString)
                }
            }
            if #available(macOS 27, *), !barList(on: displayID).open,
               updated.active == destination.active, updated.active != space {
                let naturalScrolling = UserDefaults.standard.object(forKey: "com.apple.swipescrolldirection") as? Bool ?? true
                let posted = postSpaceGesture(naturalScrolling ? 1 : -1) == 1
                log.notice("workspace transfer posted destination Space switch; accepted=\(posted, privacy: .public)")
                if posted {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
                        follow(space, on: destination.identifier, window: window, skyLight: skyLight, remaining: 4)
                    }
                    return
                }
            }
            follow(space, on: destination.identifier, window: window, skyLight: skyLight, remaining: 7)
        }
    }

    private static func follow(_ space: Space, on destination: String, window: Window?,
                               skyLight: SkyLight, remaining: Int) {
        guard let display = skyLight.displays().first(where: { $0.identifier == destination }),
              display.spaces.contains(space) else {
            followingTransfer = false
            return
        }
        if display.active == space {
            if let window { _ = requestFocus(window) }
            followingTransfer = false
            log.notice("workspace transferred; moved Space is active on the destination display")
            return
        }
        guard remaining > 0 else {
            followingTransfer = false
            log.error("workspace transferred but the moved Space did not become active after retrying focus")
            return
        }
        if let window, skyLight.contains(window, in: space) {
            let broughtForward = skyLight.bringForward(window)
            log.notice("workspace transfer requested exact-window focus; accepted=\(broughtForward, privacy: .public)")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            follow(space, on: destination, window: window, skyLight: skyLight, remaining: remaining - 1)
        }
    }
}
