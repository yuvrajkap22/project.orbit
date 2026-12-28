import AppKit
import Carbon.HIToolbox
import ApplicationServices
import OrbitCore

enum GlobalHotkeyStatus: Equatable, Sendable {
    case active(SwitcherHotkeyPreset)
    case conflict(SwitcherHotkeyPreset, OSStatus)
    case disabled
}

enum CommandTabTapStatus: Equatable, Sendable {
    case active
    case requiresAccessibility
    case failed
    case disabled
}

/// Manages BOTH:
/// 1. Non-conflicting global hotkey via Carbon `RegisterEventHotKey` (zero permissions needed!).
/// 2. Optional Accessibility-gated `CGEventTap` intercepting `⌘ + Tab` / `⌘ + ⇧ + Tab`
///    with hold-to-cycle / release-⌘-to-commit and automatic timeout recovery.
@MainActor
final class GlobalHotkeyService {
    var onHotkeyCycle: ((_ backwards: Bool, _ triggerModifier: SwitcherModifierFlags) -> Void)?
    var onCommandTabCycle: ((_ backwards: Bool) -> Void)?
    var onCommandReleased: (() -> Void)?
    var onEscapePressed: (() -> Void)?

    private(set) var hotkeyStatus: GlobalHotkeyStatus = .disabled
    private(set) var backwardHotkeyActive = false
    private(set) var commandTabStatus: CommandTabTapStatus = .disabled

    private var forwardHotKeyRef: EventHotKeyRef?
    private var backwardHotKeyRef: EventHotKeyRef?
    private var activePreset: SwitcherHotkeyPreset?
    private var eventHandlerRef: EventHandlerRef?
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var isCommandTabSessionActive = false

    private static weak var sharedTarget: GlobalHotkeyService?
    private static let hotKeySignature: OSType = 0x4F524254 // 'ORBT'
    private static let forwardHotKeyID: UInt32 = 1
    private static let backwardHotKeyID: UInt32 = 2

    func configure(with config: WindowSwitcherConfiguration) {
        Self.sharedTarget = self
        unregisterCarbonHotkey()
        stopCommandTabTap()

        if config.enableGlobalHotkey {
            registerCarbonHotkey(preset: config.hotkeyPreset)
        } else {
            hotkeyStatus = .disabled
            backwardHotkeyActive = false
            activePreset = nil
        }

        if config.replaceCommandTab {
            startCommandTabTap()
        } else {
            commandTabStatus = .disabled
        }
    }

    func tearDown() {
        unregisterCarbonHotkey()
        stopCommandTabTap()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }

    func endCommandTabSession() {
        isCommandTabSessionActive = false
    }

    var isForwardCarbonActive: Bool {
        if case .active = hotkeyStatus { return true }
        return false
    }

    // MARK: - Carbon Global Hotkey (permission-free)

    private func registerCarbonHotkey(preset: SwitcherHotkeyPreset) {
        if eventHandlerRef == nil {
            var spec = EventTypeSpec(
                eventClass: OSType(kEventClassKeyboard),
                eventKind: UInt32(kEventHotKeyPressed)
            )
            let callback: EventHandlerUPP = { _, event, _ -> OSStatus in
                var hkID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hkID
                )
                guard status == noErr,
                      hkID.signature == GlobalHotkeyService.hotKeySignature,
                      (hkID.id == GlobalHotkeyService.forwardHotKeyID || hkID.id == GlobalHotkeyService.backwardHotKeyID) else {
                    return OSStatus(eventNotHandledErr)
                }
                let backwards = hkID.id == GlobalHotkeyService.backwardHotKeyID
                Task { @MainActor in
                    guard let target = GlobalHotkeyService.sharedTarget else { return }
                    let trigger = target.activePreset?.triggerModifier ?? .option
                    target.onHotkeyCycle?(backwards, trigger)
                }
                return noErr
            }
            InstallEventHandler(GetApplicationEventTarget(), callback, 1, &spec, nil, &eventHandlerRef)
        }

        let fwdID = EventHotKeyID(signature: Self.hotKeySignature, id: Self.forwardHotKeyID)
        var fwdRef: EventHotKeyRef?
        let status = RegisterEventHotKey(
            preset.keyCode,
            preset.carbonModifiers,
            fwdID,
            GetApplicationEventTarget(),
            0,
            &fwdRef
        )
        if status == noErr, let fwdRef {
            forwardHotKeyRef = fwdRef
            activePreset = preset
            hotkeyStatus = .active(preset)
            OrbitLogger.switcher.info("Registered global hotkey \(preset.rawValue, privacy: .public)")

            if let backMods = preset.backwardCarbonModifiers {
                let bwdID = EventHotKeyID(signature: Self.hotKeySignature, id: Self.backwardHotKeyID)
                var bwdRef: EventHotKeyRef?
                let bwdStatus = RegisterEventHotKey(
                    preset.keyCode,
                    backMods,
                    bwdID,
                    GetApplicationEventTarget(),
                    0,
                    &bwdRef
                )
                if bwdStatus == noErr, let bwdRef {
                    backwardHotKeyRef = bwdRef
                    backwardHotkeyActive = true
                } else {
                    backwardHotKeyRef = nil
                    backwardHotkeyActive = false
                    OrbitLogger.switcher.warning("Backward hotkey registration failed (OSStatus \(bwdStatus))")
                }
            } else {
                backwardHotkeyActive = false
            }
        } else {
            forwardHotKeyRef = nil
            backwardHotKeyRef = nil
            backwardHotkeyActive = false
            activePreset = nil
            hotkeyStatus = .conflict(preset, status)
            OrbitLogger.switcher.warning("Hotkey \(preset.rawValue, privacy: .public) registration failed (OSStatus \(status))")
        }
    }

    private func unregisterCarbonHotkey() {
        if let ref = forwardHotKeyRef {
            UnregisterEventHotKey(ref)
            forwardHotKeyRef = nil
        }
        if let ref = backwardHotKeyRef {
            UnregisterEventHotKey(ref)
            backwardHotKeyRef = nil
        }
        backwardHotkeyActive = false
        activePreset = nil
    }

    // MARK: - Optional `⌘ + Tab` CGEventTap (Accessibility-gated)

    private func startCommandTabTap() {
        guard AXIsProcessTrusted() else {
            commandTabStatus = .requiresAccessibility
            OrbitLogger.switcher.info("Cmd+Tab replacement waiting for Accessibility permission")
            return
        }

        let mask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
            | (1 << CGEventType.tapDisabledByTimeout.rawValue)
            | (1 << CGEventType.tapDisabledByUserInput.rawValue)

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: { _, type, event, userInfo -> Unmanaged<CGEvent>? in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                let service = Unmanaged<GlobalHotkeyService>.fromOpaque(userInfo).takeUnretainedValue()
                return service.handleTapEvent(type: type, event: event)
            },
            userInfo: refcon
        ) else {
            commandTabStatus = .failed
            OrbitLogger.switcher.error("Failed to create CGEventTap for Cmd+Tab replacement")
            return
        }

        eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        commandTabStatus = .active
        OrbitLogger.switcher.info("Cmd+Tab replacement event tap enabled")
    }

    private func stopCommandTabTap() {
        isCommandTabSessionActive = false
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            eventTap = nil
        }
    }

    private nonisolated func handleTapEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // Re-enable immediately on main actor so keyboard input never freezes.
            Task { @MainActor [weak self] in
                if let tap = self?.eventTap {
                    CGEvent.tapEnable(tap: tap, enable: true)
                }
            }
            return Unmanaged.passUnretained(event)
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let flags = event.flags
        let hasCmd = flags.contains(.maskCommand)
        let hasShift = flags.contains(.maskShift)
        let hasOtherMods = flags.contains(.maskAlternate) || flags.contains(.maskControl)

        if type == .keyDown && keyCode == Int64(kVK_Tab) && hasCmd && !hasOtherMods {
            MainActor.assumeIsolated {
                isCommandTabSessionActive = true
                onCommandTabCycle?(hasShift)
            }
            return nil // Swallow system Cmd+Tab so ORBIT's unified switcher handles it.
        }

        if type == .keyDown && keyCode == Int64(kVK_Escape) {
            let active = MainActor.assumeIsolated { isCommandTabSessionActive }
            if active {
                MainActor.assumeIsolated {
                    isCommandTabSessionActive = false
                    onEscapePressed?()
                }
                return nil
            }
        }

        if type == .flagsChanged && !hasCmd {
            let active = MainActor.assumeIsolated { isCommandTabSessionActive }
            if active {
                MainActor.assumeIsolated {
                    isCommandTabSessionActive = false
                    onCommandReleased?()
                }
            }
        }

        return Unmanaged.passUnretained(event)
    }
}
