import AppKit
import SwiftUI
import OrbitCore

/// Renders a crisp, vertically centered monochrome template `NSImage` for the macOS menu bar
/// so CPU/Memory/GPU SF Symbol icons and tabular digits align precisely in Light and Dark menu bars.
@MainActor
enum OrbitMenuBarRenderer {
    struct Entry: Equatable {
        let symbolName: String
        let valueText: String
    }

    private static var lastEntries: [Entry] = []
    private static var lastImage: NSImage?

    static func renderStatusImage(entries: [Entry]) -> NSImage {
        guard !entries.isEmpty else {
            return OrbitMenuBarIcon.templateImage
        }
        if entries == lastEntries, let lastImage {
            return lastImage
        }

        let barHeight: CGFloat = 22
        let font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        let textAttributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.black
        ]
        let symbolConfig = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)

        let iconTextGap: CGFloat = 3.5
        let itemGap: CGFloat = 9
        let horizontalPadding: CGFloat = 2

        var renderedItems: [(symbol: NSImage?, text: NSAttributedString, width: CGFloat)] = []
        var totalWidth: CGFloat = horizontalPadding * 2

        for (index, entry) in entries.enumerated() {
            let symbol = NSImage(systemSymbolName: entry.symbolName, accessibilityDescription: nil)?
                .withSymbolConfiguration(symbolConfig)
            let attr = NSAttributedString(string: entry.valueText, attributes: textAttributes)
            let iconWidth = symbol?.size.width ?? 0
            let textWidth = ceil(attr.size().width)
            let itemWidth = iconWidth + (iconWidth > 0 ? iconTextGap : 0) + textWidth
            renderedItems.append((symbol, attr, itemWidth))
            totalWidth += itemWidth
            if index < entries.count - 1 {
                totalWidth += itemGap
            }
        }

        let image = NSImage(size: NSSize(width: ceil(totalWidth), height: barHeight), flipped: false) { _ in
            var x = horizontalPadding
            for item in renderedItems {
                if let symbol = item.symbol {
                    let iconSize = symbol.size
                    let iconY = (barHeight - iconSize.height) / 2
                    let rect = NSRect(x: x, y: iconY, width: iconSize.width, height: iconSize.height)
                    NSColor.black.set()
                    symbol.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0)
                    x += iconSize.width + iconTextGap
                }
                let textSize = item.text.size()
                let textY = (barHeight - textSize.height) / 2 - 0.5
                item.text.draw(at: NSPoint(x: x, y: textY))
                x += ceil(textSize.width) + itemGap
            }
            return true
        }
        image.isTemplate = true
        lastEntries = entries
        lastImage = image
        return image
    }
}

/// Native AppKit `NSVisualEffectView` wrapper giving popovers and standalone windows
/// authentic macOS frosted translucency that automatically respects Reduce Transparency.
struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .popover
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    var state: NSVisualEffectView.State = .active
    var emphasized: Bool = false
    var cornerRadius: CGFloat = 0

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        configure(view)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        configure(nsView)
    }

    private func configure(_ view: NSVisualEffectView) {
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        view.isEmphasized = emphasized
        if cornerRadius > 0 {
            view.wantsLayer = true
            view.layer?.cornerRadius = cornerRadius
            view.layer?.cornerCurve = .continuous
            view.layer?.masksToBounds = true
        } else {
            view.layer?.cornerRadius = 0
            view.layer?.masksToBounds = false
        }
    }
}
