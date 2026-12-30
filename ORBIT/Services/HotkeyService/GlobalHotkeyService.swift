import AppKit
import Carbon.HIToolbox
import ApplicationServices
import OrbitCore

enum GlobalHotkeyStatus: Equatable, Sendable {
    case active(SwitcherHotkeyPreset)
    case conflict(SwitcherHotkeyPreset, OSStatus)
    case disabled
}

enum SnapHotkeyStatus: Equatable, Sendable {
    case active(WindowSnapHotkeyBinding)
    case conflict(WindowSnapHotkeyBinding, OSStatus)
    case conflictWithSwitcher(WindowSnapHotkeyBinding)
    case conflictWithQuickPaste(WindowSnapHotkeyBinding)
    case duplicate(WindowSnapHotkeyBinding, WindowSnapAction)
    case disabled
}

enum QuickPasteHotkeyStatus: Equatable, Sendable {
    case active(WindowSnapHotkeyBinding)
    case conflict(WindowSnapHotkeyBinding, OSStatus)
    case conflictWithSwitcher(WindowSnapHotkeyBinding)
    case conflictWithWindowSnap(WindowSnapHotkeyBinding, WindowSnapAction)
    case disabled
}

enum CommandTabTapStatus: Equatable, Sendable {
    case active
    case requiresAccessibility
    case failed
    case disabled
}

/// Manages:
/// 1. Non-conflicting global switcher hotkey via Carbon `RegisterEventHotKey` (zero permissions needed).
/// 2. Configurable global window-snap hotkeys via Carbon `RegisterEventHotKey`.
/// 3. Optional Accessibility-gated `CGEventTap` intercepting `⌘ + Tab` / `⌘ + ⇧ + Tab`.
@MainActor
final class GlobalHotkeyService {
    var onHotkeyCycle: ((_ backwards: Bool, _ triggerModifier: SwitcherModifierFlags) -> Void)?
    var onWindowSnapHotkey: ((_ action: WindowSnapAction) -> Void)?
    var onQuickPasteHotkey: (() -> Void)?
    var onCommandTabCycle: ((_ backwards: Bool) -> Void)?
    var onCommandReleased: (() -> Void)?
    var onEscapePressed: (() -> Void)?

    private(set) var hotkeyStatus: GlobalHotkeyStatus = .disabled
    private(set) var snapHotkeyStatuses: [WindowSnapAction: SnapHotkeyStatus] = [:]
    private(set) var quickPasteStatus: QuickPasteHotkeyStatus = .disabled
    private(set) var backwardHotkeyActive = false
    private(set) var commandTabStatus: CommandTabTapStatus = .disabled

    private var forwardHotKeyRef: EventHotKeyRef?
    private var backwardHotKeyRef: EventHotKeyRef?
    private var snapHotKeyRefs: [UInt32: EventHotKeyRef] = [:]
    private var snapActionsByID: [UInt32: WindowSnapAction] = [:]
    private var quickPasteHotKeyRef: EventHotKeyRef?
    private var activePreset: SwitcherHotkeyPreset?
    private var eventHandlerRef: EventHandlerRef?
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var isCommandTabSessionActive = false
    private var lastSwitcherKeySignature: String?
    private var lastSnapKeySignature: String?
    private var lastQuickPasteKeySignature: String?
    private var areSnapHotkeysSuspended = false
    private var isQuickPasteHotkeySuspended = false

    private static weak var sharedTarget: GlobalHotkeyService?
    private static let hotKeySignature: OSType = 0x4F524254 // 'ORBT'
    private static let snapHotKeySignature: OSType = 0x4F524253 // 'ORBS'
    private static let quickPasteHotKeySignature: OSType = 0x4F524243 // 'ORBC'
    private static let forwardHotKeyID: UInt32 = 1
    private static let backwardHotKeyID: UInt32 = 2
    private static let snapHotKeyIDBase: UInt32 = 100
    private static let quickPasteHotKeyID: UInt32 = 200

    func configure(with config: WindowSwitcherConfiguration, force: Bool = false) {
        Self.sharedTarget = self
        let signature = "\(config.enableGlobalHotkey)|\(config.hotkeyPreset.rawValue)|\(config.replaceCommandTab)|\(AXIsProcessTrusted())"
        if !force && signature == lastSwitcherKeySignature {
            return
        }
        lastSwitcherKeySignature = signature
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

    func setSnapHotkeysSuspended(
        _ suspended: Bool,
        windowMgmtConfig: WindowManagementConfiguration,
        switcherConfig: WindowSwitcherConfiguration
    ) {
        guard areSnapHotkeysSuspended != suspended else { return }
        areSnapHotkeysSuspended = suspended
        if suspended {
            unregisterSnapHotkeys()
            lastSnapKeySignature = nil
        } else {
            configureWindowManagementHotkeys(with: windowMgmtConfig, switcherConfig: switcherConfig, force: true)
        }
    }

    func configureWindowManagementHotkeys(
        with config: WindowManagementConfiguration,
        switcherConfig: WindowSwitcherConfiguration,
        quickPasteConfig: ClipboardConfiguration? = nil,
        force: Bool = false
    ) {
        Self.sharedTarget = self
        if areSnapHotkeysSuspended {
            return
        }
        let qpKey = (quickPasteConfig?.quickPasteEnabled == true ? quickPasteConfig?.quickPasteHotkey : nil)
        let qpSig = qpKey.map { "\($0.carbonModifiers):\($0.keyCode)" } ?? "none"
        let bindingsSig = WindowSnapAction.allCases
            .compactMap { action -> String? in
                guard let b = config.binding(for: action) else { return nil }
                return "\(action.rawValue)=\(b.carbonModifiers):\(b.keyCode)"
            }
            .joined(separator: ",")
        let signature = "\(config.enabled)|\(config.hotkeysEnabled)|\(switcherConfig.enableGlobalHotkey)|\(switcherConfig.hotkeyPreset.rawValue)|\(qpSig)|\(bindingsSig)"
        if !force && signature == lastSnapKeySignature {
            return
        }
        lastSnapKeySignature = signature
        unregisterSnapHotkeys()

        guard config.enabled, config.hotkeysEnabled else {
            var map: [WindowSnapAction: SnapHotkeyStatus] = [:]
            for action in WindowSnapAction.allCases {
                map[action] = .disabled
            }
            snapHotkeyStatuses = map
            return
        }

        installEventHandlerIfNeeded()

        var statuses: [WindowSnapAction: SnapHotkeyStatus] = [:]
        var seenChordOwner: [String: WindowSnapAction] = [:]

        for (index, action) in WindowSnapAction.allCases.enumerated() {
            guard let binding = config.binding(for: action) else {
                statuses[action] = .disabled
                continue
            }

            if switcherConfig.enableGlobalHotkey && binding.conflicts(with: switcherConfig.hotkeyPreset) {
                statuses[action] = .conflictWithSwitcher(binding)
                OrbitLogger.switcher.warning("Snap hotkey \(binding.displayName, privacy: .public) for \(action.rawValue, privacy: .public) conflicts with switcher hotkey")
                continue
            }

            if let qpKey, binding.matches(keyCode: qpKey.keyCode, carbonModifiers: qpKey.carbonModifiers) {
                statuses[action] = .conflictWithQuickPaste(binding)
                OrbitLogger.switcher.warning("Snap hotkey \(binding.displayName, privacy: .public) for \(action.rawValue, privacy: .public) conflicts with Quick-Paste hotkey")
                continue
            }

            let chordKey = "\(binding.carbonModifiers):\(binding.keyCode)"
            if let existingOwner = seenChordOwner[chordKey] {
                statuses[action] = .duplicate(binding, existingOwner)
                OrbitLogger.switcher.warning("Snap hotkey \(binding.displayName, privacy: .public) duplicated between \(existingOwner.rawValue, privacy: .public) and \(action.rawValue, privacy: .public)")
                continue
            }
            seenChordOwner[chordKey] = action

            let id = Self.snapHotKeyIDBase + UInt32(index)
            let hotKeyID = EventHotKeyID(signature: Self.snapHotKeySignature, id: id)
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(
                binding.keyCode,
                binding.carbonModifiers,
                hotKeyID,
                GetApplicationEventTarget(),
                0,
                &ref
            )
            if status == noErr, let ref {
                snapHotKeyRefs[id] = ref
                snapActionsByID[id] = action
                statuses[action] = .active(binding)
                OrbitLogger.switcher.info("Registered snap hotkey \(binding.displayName, privacy: .public) for \(action.rawValue, privacy: .public)")
            } else {
                statuses[action] = .conflict(binding, status)
                OrbitLogger.switcher.warning("Snap hotkey \(binding.displayName, privacy: .public) for \(action.rawValue, privacy: .public) failed (OSStatus \(status))")
            }
        }
        snapHotkeyStatuses = statuses
    }

    func setQuickPasteHotkeySuspended(
        _ suspended: Bool,
        clipboardConfig: ClipboardConfiguration,
        windowMgmtConfig: WindowManagementConfiguration,
        switcherConfig: WindowSwitcherConfiguration
    ) {
        guard isQuickPasteHotkeySuspended != suspended else { return }
        isQuickPasteHotkeySuspended = suspended
        if suspended {
            unregisterQuickPasteHotkey()
            lastQuickPasteKeySignature = nil
        } else {
            configureQuickPasteHotkey(
                clipboardConfig: clipboardConfig,
                windowMgmtConfig: windowMgmtConfig,
                switcherConfig: switcherConfig,
                force: true
            )
        }
    }

    func configureQuickPasteHotkey(
        clipboardConfig: ClipboardConfiguration,
        windowMgmtConfig: WindowManagementConfiguration,
        switcherConfig: WindowSwitcherConfiguration,
        force: Bool = false
    ) {
        Self.sharedTarget = self
        if isQuickPasteHotkeySuspended {
            return
        }
        let binding = clipboardConfig.quickPasteEnabled ? clipboardConfig.quickPasteHotkey : nil
        let snapSig = WindowSnapAction.allCases
            .compactMap { a in windowMgmtConfig.binding(for: a).map { "\(a.rawValue)=\($0.carbonModifiers):\($0.keyCode)" } }
            .joined(separator: ",")
        let sig = "\(clipboardConfig.quickPasteEnabled)|\(binding?.carbonModifiers ?? 0):\(binding?.keyCode ?? 0)|\(switcherConfig.enableGlobalHotkey)|\(switcherConfig.hotkeyPreset.rawValue)|\(windowMgmtConfig.enabled)|\(windowMgmtConfig.hotkeysEnabled)|\(snapSig)"
        if !force && sig == lastQuickPasteKeySignature {
            return
        }
        lastQuickPasteKeySignature = sig
        unregisterQuickPasteHotkey()

        guard let binding else {
            quickPasteStatus = .disabled
            return
        }

        if switcherConfig.enableGlobalHotkey && binding.conflicts(with: switcherConfig.hotkeyPreset) {
            quickPasteStatus = .conflictWithSwitcher(binding)
            OrbitLogger.switcher.warning("Quick-Paste hotkey \(binding.displayName, privacy: .public) conflicts with switcher hotkey")
            return
        }

        if windowMgmtConfig.enabled && windowMgmtConfig.hotkeysEnabled {
            for action in WindowSnapAction.allCases {
                if let snapBinding = windowMgmtConfig.binding(for: action),
                   snapBinding.matches(keyCode: binding.keyCode, carbonModifiers: binding.carbonModifiers) {
                    quickPasteStatus = .conflictWithWindowSnap(binding, action)
                    OrbitLogger.switcher.warning("Quick-Paste hotkey \(binding.displayName, privacy: .public) conflicts with snap action \(action.rawValue, privacy: .public)")
                    return
                }
            }
        }

        installEventHandlerIfNeeded()
        let id = EventHotKeyID(signature: Self.quickPasteHotKeySignature, id: Self.quickPasteHotKeyID)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            binding.keyCode,
            binding.carbonModifiers,
            id,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr, let ref {
            quickPasteHotKeyRef = ref
            quickPasteStatus = .active(binding)
            OrbitLogger.switcher.info("Registered Quick-Paste hotkey \(binding.displayName, privacy: .public)")
        } else {
            quickPasteStatus = .conflict(binding, status)
            OrbitLogger.switcher.warning("Quick-Paste hotkey \(binding.displayName, privacy: .public) failed (OSStatus \(status))")
        }
    }

    func tearDown() {
        unregisterCarbonHotkey()
        unregisterSnapHotkeys()
        unregisterQuickPasteHotkey()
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

    private func installEventHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }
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
            guard status == noErr else {
                if hkID.signature == GlobalHotkeyService.quickPasteHotKeySignature,
               hkID.id == GlobalHotkeyService.quickPasteHotKeyID {
                Task { @MainActor in
                    guard let target = GlobalHotkeyService.sharedTarget else { return }
                    OrbitLogger.switcher.info("Carbon Quick-Paste hotkey fired")
                    target.onQuickPasteHotkey?()
                }
                return noErr
            }

            return OSStatus(eventNotHandledErr)
            }

            if hkID.signature == GlobalHotkeyService.hotKeySignature,
               (hkID.id == GlobalHotkeyService.forwardHotKeyID || hkID.id == GlobalHotkeyService.backwardHotKeyID) {
                let backwards = hkID.id == GlobalHotkeyService.backwardHotKeyID
                Task { @MainActor in
                    guard let target = GlobalHotkeyService.sharedTarget else { return }
                    let trigger = target.activePreset?.triggerModifier ?? .option
                    target.onHotkeyCycle?(backwards, trigger)
                }
                return noErr
            }

            if hkID.signature == GlobalHotkeyService.snapHotKeySignature {
                let id = hkID.id
                Task { @MainActor in
                    guard let target = GlobalHotkeyService.sharedTarget,
                          let action = target.snapActionsByID[id] else { return }
                    OrbitLogger.switcher.info("Carbon snap hotkey fired: \(action.rawValue, privacy: .public)")
                    target.onWindowSnapHotkey?(action)
                }
                return noErr
            }

            if hkID.signature == GlobalHotkeyService.quickPasteHotKeySignature,
               hkID.id == GlobalHotkeyService.quickPasteHotKeyID {
                Task { @MainActor in
                    guard let target = GlobalHotkeyService.sharedTarget else { return }
                    OrbitLogger.switcher.info("Carbon Quick-Paste hotkey fired")
                    target.onQuickPasteHotkey?()
                }
                return noErr
            }

            return OSStatus(eventNotHandledErr)
        }
        InstallEventHandler(GetApplicationEventTarget(), callback, 1, &spec, nil, &eventHandlerRef)
    }

    private func registerCarbonHotkey(preset: SwitcherHotkeyPreset) {
        installEventHandlerIfNeeded()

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

    private func unregisterSnapHotkeys() {
        for ref in snapHotKeyRefs.values {
            UnregisterEventHotKey(ref)
        }
        snapHotKeyRefs.removeAll()
        snapActionsByID.removeAll()
    }

    private func unregisterQuickPasteHotkey() {
        if let ref = quickPasteHotKeyRef {
            UnregisterEventHotKey(ref)
            quickPasteHotKeyRef = nil
        }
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
