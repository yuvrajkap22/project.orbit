import AppKit
import Combine
import SwiftUI
import OrbitCore

enum MenuBarPopoverTab: String, CaseIterable, Identifiable {
    case cpu = "CPU"
    case ram = "RAM"
    case battery = "Battery"
    case network = "Network"
    case disk = "Disk"
    case gpu = "GPU"

    var id: String { rawValue }
}

/// Manages ONE compact `NSStatusItem` hosting a tight, Stats.app-style horizontal strip of
/// independently clickable widget segments (`CPU`, `RAM`, `Battery`, `GPU`, `Net`, `Storage`).
/// - Eliminates the huge 26pt macOS gaps between separate `NSStatusItem`s.
/// - Guarantees disabled widgets disappear immediately (never stuck in the menu bar).
/// - Clicking the CPU segment opens the CPU tab anchored directly beneath CPU;
///   clicking RAM opens RAM anchored beneath RAM; clicking Battery opens Battery anchored beneath Battery.
@MainActor
final class MenuBarStatusController: NSObject, NSPopoverDelegate {
    private let model: OrbitAppModel
    private let onOpenWindow: (NavigationSection?) -> Void

    private var statusItem: NSStatusItem?
    private var stripView: OrbitMenuBarStripView?
    private var activeSegmentID: String?
    private var cancellables: Set<AnyCancellable> = []

    private lazy var popover: NSPopover = {
        let p = NSPopover()
        p.behavior = .transient
        p.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        p.delegate = self
        p.contentViewController = makeHostingController()
        return p
    }()

    init(model: OrbitAppModel, onOpenWindow: @escaping (NavigationSection?) -> Void) {
        self.model = model
        self.onOpenWindow = onOpenWindow
        super.init()
        setupStatusItem()
        bindModel()
        syncStrip()
    }

    func tearDown() {
        closePopover()
        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
        stripView = nil
        cancellables.removeAll()
    }

    func closePopover() {
        if popover.isShown {
            popover.performClose(nil)
        }
        model.isMenuBarPopoverVisible = false
        activeSegmentID = nil
        stripView?.setActiveSegment(nil)
    }

    // MARK: - NSPopoverDelegate

    func popoverDidClose(_ notification: Notification) {
        model.isMenuBarPopoverVisible = false
        activeSegmentID = nil
        stripView?.setActiveSegment(nil)
    }

    // MARK: - Setup

    private func makeHostingController() -> NSHostingController<AnyView> {
        let root = MenuBarPopoverView(onOpenWindow: { [weak self] section in
            self?.closePopover()
            self?.onOpenWindow(section)
        })
        .environmentObject(model)
        let vc = NSHostingController(rootView: AnyView(root))
        vc.sizingOptions = [.preferredContentSize]
        return vc
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "ORBIT.MenuBar.Strip"

        let view = OrbitMenuBarStripView(
            onSegmentClick: { [weak self] id, segmentRect, isRightClick in
                self?.handleSegmentClick(id: id, rect: segmentRect, isRightClick: isRightClick)
            }
        )
        if let button = item.button {
            button.title = ""
            button.image = nil
            button.addSubview(view)
            view.frame = button.bounds
            view.autoresizingMask = [.width, .height]
        }
        self.statusItem = item
        self.stripView = view
    }

    private func bindModel() {
        model.$menuBarConfig
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncStrip()
            }
            .store(in: &cancellables)

        model.$snapshot
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncStrip()
            }
            .store(in: &cancellables)

        model.$isMonitoringPaused
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncStrip()
            }
            .store(in: &cancellables)
    }

    private func syncStrip() {
        guard let item = statusItem, let view = stripView else { return }

        let activeWidgets = model.menuBarConfig.activeOrderedWidgets
        var segments: [OrbitMenuBarStripView.Segment] = []

        for widget in activeWidgets {
            guard let entry = model.menuBarEntry(for: widget) else { continue }
            segments.append(
                OrbitMenuBarStripView.Segment(
                    id: widget.rawValue,
                    symbolName: entry.symbolName,
                    valueText: entry.valueText,
                    accessibilityLabel: "Orbit \(widget.displayName) \(entry.valueText)"
                )
            )
        }

        // Fallback to minimal ORBIT icon only when no inline widgets are enabled.
        if segments.isEmpty {
            segments = [
                OrbitMenuBarStripView.Segment(
                    id: "orbit.icon",
                    symbolName: nil,
                    valueText: "",
                    accessibilityLabel: "Orbit"
                )
            ]
        }

        // If the currently open popover's widget was just turned OFF, close it cleanly.
        if let activeID = activeSegmentID, !segments.contains(where: { $0.id == activeID }) {
            closePopover()
        }

        let totalWidth = view.update(segments: segments)
        item.length = totalWidth
        if let button = item.button {
            view.frame = NSRect(x: 0, y: 0, width: totalWidth, height: button.bounds.height > 0 ? button.bounds.height : 22)
        }
    }

    private func handleSegmentClick(id: String, rect: NSRect, isRightClick: Bool) {
        if isRightClick {
            closePopover()
            onOpenWindow(section(for: id))
            return
        }

        // Clicking the same segment closes the popover.
        if popover.isShown && activeSegmentID == id {
            closePopover()
            return
        }

        // Select the exact tab matching the clicked icon/usage!
        if let widget = MenuBarWidgetKind(rawValue: id) {
            switch widget {
            case .cpu: model.selectedMenuBarTab = .cpu
            case .memory: model.selectedMenuBarTab = .ram
            case .battery: model.selectedMenuBarTab = .battery
            case .networkDown, .networkUp: model.selectedMenuBarTab = .network
            case .storage: model.selectedMenuBarTab = .disk
            case .gpu: model.selectedMenuBarTab = .gpu
            }
        } else {
            // Icon-only fallback: pick the first available tab
            model.selectedMenuBarTab = availablePopoverTabFallback()
        }

        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        if popover.isShown {
            popover.performClose(nil)
        }

        activeSegmentID = id
        stripView?.setActiveSegment(id)
        model.isMenuBarPopoverVisible = true
        model.refresh(forceProcessScan: true)

        guard let anchorView = stripView else { return }
        popover.show(relativeTo: rect, of: anchorView, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func availablePopoverTabFallback() -> MenuBarPopoverTab {
        let enabled = model.menuBarConfig.enabledWidgets
        if enabled.contains(.cpu) { return .cpu }
        if enabled.contains(.memory) { return .ram }
        if enabled.contains(.battery) { return .battery }
        if enabled.contains(.networkDown) || enabled.contains(.networkUp) { return .network }
        if enabled.contains(.storage) { return .disk }
        if enabled.contains(.gpu) { return .gpu }
        return .cpu
    }

    private func section(for id: String) -> NavigationSection {
        guard let widget = MenuBarWidgetKind(rawValue: id) else { return .overview }
        switch widget {
        case .cpu, .memory, .gpu: return .systemMonitor
        case .networkDown, .networkUp: return .network
        case .battery: return .battery
        case .storage: return .storage
        }
    }
}

/// Custom AppKit strip view rendered inside ONE `NSStatusItem` with tight Stats.app-style spacing,
/// subtle per-segment hover highlight, and exact per-segment click hit-testing.
private final class OrbitMenuBarStripView: NSView {
    struct Segment: Equatable {
        let id: String
        let symbolName: String?
        let valueText: String
        let accessibilityLabel: String
    }

    private let onSegmentClick: (String, NSRect, Bool) -> Void
    private var segments: [Segment] = []
    private var segmentRects: [String: NSRect] = [:]
    private var hoveredID: String?
    private var activeID: String?
    private var trackingArea: NSTrackingArea?
    private var lastBarHeight: CGFloat = 0
    private var lastTotalWidth: CGFloat = 0
    private var tintedImageCache: [String: NSImage] = [:]
    private var lastCacheIsDark: Bool?

    private let horizontalOuterPadding: CGFloat = 5
    private let segmentInnerPadding: CGFloat = 5
    private let segmentGap: CGFloat = 2
    private let iconTextGap: CGFloat = 3.5

    init(onSegmentClick: @escaping (String, NSRect, Bool) -> Void) {
        self.onSegmentClick = onSegmentClick
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { false }

    func setActiveSegment(_ id: String?) {
        guard activeID != id else { return }
        activeID = id
        needsDisplay = true
    }

    @discardableResult
    func update(segments newSegments: [Segment]) -> CGFloat {
        let barH: CGFloat = max(22, bounds.height)
        if segments == newSegments && abs(lastBarHeight - barH) < 0.5 && lastTotalWidth > 0 {
            return lastTotalWidth
        }
        segments = newSegments
        lastBarHeight = barH

        let font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        let textAttributes: [NSAttributedString.Key: Any] = [.font: font]
        let symbolConfig = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .medium)

        var x = horizontalOuterPadding
        var rects: [String: NSRect] = [:]

        for (index, seg) in segments.enumerated() {
            let contentWidth: CGFloat
            if seg.id == "orbit.icon" {
                contentWidth = OrbitMenuBarIcon.templateImage.size.width
            } else {
                let symbolW = seg.symbolName.flatMap {
                    NSImage(systemSymbolName: $0, accessibilityDescription: nil)?
                        .withSymbolConfiguration(symbolConfig)?.size.width
                } ?? 0
                let textW = ceil(NSAttributedString(string: seg.valueText, attributes: textAttributes).size().width)
                contentWidth = symbolW + (symbolW > 0 && !seg.valueText.isEmpty ? iconTextGap : 0) + textW
            }

            let segW = contentWidth + segmentInnerPadding * 2
            rects[seg.id] = NSRect(x: x, y: 0, width: segW, height: barH)
            x += segW
            if index < segments.count - 1 {
                x += segmentGap
            }
        }

        segmentRects = rects
        let totalWidth = ceil(x + horizontalOuterPadding)
        lastTotalWidth = totalWidth
        needsDisplay = true
        return totalWidth
    }

    override func draw(_ dirtyRect: NSRect) {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let inkColor: NSColor = isDark ? .white : .black
        let font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        let textAttributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: inkColor
        ]
        let symbolConfig = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .medium)
        let height = bounds.height

        for seg in segments {
            guard let rect = segmentRects[seg.id] else { continue }

            // Subtle rounded highlight pill when hovered or active
            if seg.id == activeID || seg.id == hoveredID {
                let pillRect = rect.insetBy(dx: 0.5, dy: 2)
                let path = NSBezierPath(roundedRect: pillRect, xRadius: 4.5, yRadius: 4.5)
                let alpha: CGFloat = seg.id == activeID ? (isDark ? 0.22 : 0.14) : (isDark ? 0.12 : 0.08)
                inkColor.withAlphaComponent(alpha).setFill()
                path.fill()
            }

            if seg.id == "orbit.icon" {
                let img = OrbitMenuBarIcon.templateImage
                let drawRect = NSRect(
                    x: rect.minX + (rect.width - img.size.width) / 2,
                    y: (height - img.size.height) / 2,
                    width: img.size.width,
                    height: img.size.height
                )
                drawTinted(img, key: "orbit.icon", in: drawRect, isDark: isDark, color: inkColor)
            } else {
                var x = rect.minX + segmentInnerPadding
                if let name = seg.symbolName,
                   let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                       .withSymbolConfiguration(symbolConfig) {
                    let sSize = symbol.size
                    let drawRect = NSRect(x: x, y: (height - sSize.height) / 2, width: sSize.width, height: sSize.height)
                    drawTinted(symbol, key: name, in: drawRect, isDark: isDark, color: inkColor)
                    x += sSize.width + iconTextGap
                }
                if !seg.valueText.isEmpty {
                    let attr = NSAttributedString(string: seg.valueText, attributes: textAttributes)
                    let tSize = attr.size()
                    attr.draw(at: NSPoint(x: x, y: (height - tSize.height) / 2 - 0.5))
                }
            }
        }
    }

    private func drawTinted(_ image: NSImage, key: String, in rect: NSRect, isDark: Bool, color: NSColor) {
        if lastCacheIsDark != isDark {
            tintedImageCache.removeAll(keepingCapacity: true)
            lastCacheIsDark = isDark
        }
        let cached: NSImage
        if let existing = tintedImageCache[key] {
            cached = existing
        } else {
            guard let copy = image.copy() as? NSImage else { return }
            copy.isTemplate = false
            copy.lockFocus()
            color.set()
            NSRect(origin: .zero, size: copy.size).fill(using: .sourceAtop)
            copy.unlockFocus()
            tintedImageCache[key] = copy
            cached = copy
        }
        cached.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        let hit = segmentAt(pt)?.id
        if hoveredID != hit {
            hoveredID = hit
            needsDisplay = true
        }
    }

    override func mouseExited(with event: NSEvent) {
        if hoveredID != nil {
            hoveredID = nil
            needsDisplay = true
        }
    }

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        guard let seg = segmentAt(pt), let rect = segmentRects[seg.id] else { return }
        onSegmentClick(seg.id, rect, false)
    }

    override func rightMouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        guard let seg = segmentAt(pt), let rect = segmentRects[seg.id] else { return }
        onSegmentClick(seg.id, rect, true)
    }

    private func segmentAt(_ point: NSPoint) -> Segment? {
        for seg in segments {
            if let rect = segmentRects[seg.id], rect.contains(point) {
                return seg
            }
        }
        return segments.first
    }
}
