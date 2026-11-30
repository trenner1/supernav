import AppKit
import Carbon.HIToolbox

enum TahoeHotKeys {
    private struct Shortcut {
        let keyCode: UInt32
        let modifiers: UInt32
        let perform: () -> Void
    }

    private static let signature: OSType = 0x534E4156 // SNAV
    private static var registrations: [EventHotKeyRef] = []
    private static var pressed: Set<UInt32> = []

    private static let shortcuts: [Shortcut] = {
        let controlShift = UInt32(controlKey | shiftKey)
        let controlCommand = UInt32(controlKey | cmdKey)
        var shortcuts = [Shortcut(keyCode: UInt32(kVK_Space), modifiers: controlShift, perform: jumpBack)]
        for direction in Direction.allCases {
            let keyCode = UInt32(direction.keyCode)
            shortcuts.append(Shortcut(keyCode: keyCode, modifiers: controlShift) {
                focusMonitor(direction)
            })
            guard WorkspaceMove.isAvailable else { continue }
            if direction == .left || direction == .right {
                shortcuts.append(Shortcut(keyCode: keyCode, modifiers: controlCommand) {
                    WorkspaceMove.perform(.slot(direction))
                })
            }
            shortcuts.append(Shortcut(keyCode: keyCode, modifiers: controlCommand | UInt32(shiftKey)) {
                WorkspaceMove.perform(.monitor(direction))
            })
        }
        return shortcuts
    }()

    @discardableResult
    static func install() -> Int {
        let target = GetApplicationEventTarget()
        var interests = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))
        ]
        let status = InstallEventHandler(target, { _, event, _ in
            guard let event else { return OSStatus(eventNotHandledErr) }
            return TahoeHotKeys.handle(event)
        }, interests.count, &interests, nil, nil)
        guard status == noErr else {
            log.error("shortcut event handler could not be installed: \(status, privacy: .public)")
            return 0
        }

        for (index, shortcut) in shortcuts.enumerated() {
            let id = EventHotKeyID(signature: signature, id: UInt32(index))
            var registration: EventHotKeyRef?
            let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, id, target, 0, &registration)
            if status == noErr, let registration {
                registrations.append(registration)
            } else {
                log.error("could not register SuperNav shortcut \(index, privacy: .public): \(status, privacy: .public)")
            }
        }
        log.notice("registered \(registrations.count, privacy: .public) of \(shortcuts.count, privacy: .public) SuperNav shortcuts without a keyboard event tap")
        return registrations.count
    }

    private static func handle(_ event: EventRef) -> OSStatus {
        var id = EventHotKeyID()
        let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                       EventParamType(typeEventHotKeyID), nil,
                                       MemoryLayout<EventHotKeyID>.size, nil, &id)
        guard status == noErr, id.signature == signature,
              shortcuts.indices.contains(Int(id.id)) else { return OSStatus(eventNotHandledErr) }
        if GetEventKind(event) == UInt32(kEventHotKeyReleased) {
            pressed.remove(id.id)
            return noErr
        }

        // Carbon binds Control without distinguishing its sides. Preserve left-Control
        // activation when Quartz exposes the physical modifier state.
        let flags = CGEventSource.flagsState(.combinedSessionState).rawValue
        let rightOnly = flags & UInt64(NX_DEVICERCTLKEYMASK) != 0 && flags & UInt64(NX_DEVICELCTLKEYMASK) == 0
        guard !rightOnly, pressed.insert(id.id).inserted else { return noErr }
        DispatchQueue.main.async(execute: shortcuts[Int(id.id)].perform)
        return noErr
    }
}
