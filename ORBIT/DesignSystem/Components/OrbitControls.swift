import SwiftUI

/// Brand-aligned flat dropdown trigger matching the `Orbit Bento` identity
/// (`#F5F6FA` `16px`-radius surface, `1px` `#E6E8EF` hairline, trailing chevron, zero default macOS grey chrome).
struct OrbitPillMenu<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @State private var isHovering = false
    let label: String
    var isDisabled: Bool = false
    @ViewBuilder let content: () -> Content

    init(_ label: String, disabled: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.label = label
        self.isDisabled = disabled
        self.content = content
    }

    var body: some View {
        Menu {
            content()
        } label: {
            HStack(spacing: 8) {
                Text(label)
                    .font(OrbitTypography.mono)
                    .foregroundStyle(isDisabled ? OrbitColors.secondaryInk(scheme) : OrbitColors.primaryInk(scheme))
                    .monospacedDigit()
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: OrbitIconScale.small, weight: .semibold))
                    .foregroundStyle(isHovering && !isDisabled ? OrbitColors.primaryInk(scheme) : OrbitColors.secondaryInk(scheme))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                OrbitColors.subtleWell(scheme),
                in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.control, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: OrbitTheme.Radius.control, style: .continuous)
                    .strokeBorder(
                        isHovering && !isDisabled ? OrbitColors.strongHairline(scheme) : OrbitColors.hairline(scheme),
                        lineWidth: 1
                    )
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.55 : 1.0)
        .onHover { isHovering = $0 }
        .fixedSize()
    }
}

/// Brand-aligned segmented capsule selector with gliding `matchedGeometryEffect` active ink pill
/// (`#11131A` light / `#F3F5FA` dark), `4px` inner track padding, and explicit hover feedback.
struct OrbitSegmentedPills<Selection: Hashable>: View {
    struct Option: Identifiable {
        let value: Selection
        let label: String
        var id: Selection { value }
    }

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var pillNamespace
    @State private var hoveredValue: Selection?

    @Binding var selection: Selection
    let options: [Option]

    init(selection: Binding<Selection>, options: [(Selection, String)]) {
        self._selection = selection
        self.options = options.map { Option(value: $0.0, label: $0.1) }
    }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options) { option in
                let isSelected = selection == option.value
                let isHovered = hoveredValue == option.value
                Button {
                    if reduceMotion {
                        selection = option.value
                    } else {
                        withAnimation(OrbitMotion.resolve(systemReduceMotion: false, kind: .quick)) {
                            selection = option.value
                        }
                    }
                } label: {
                    Text(option.label)
                        .font(OrbitTypography.caption.weight(isSelected ? .semibold : .medium))
                        .foregroundStyle(
                            isSelected
                                ? OrbitColors.onInkPill(scheme)
                                : (isHovered ? OrbitColors.primaryInk(scheme) : OrbitColors.secondaryInk(scheme))
                        )
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(OrbitColors.inkPill(scheme))
                                    .matchedGeometryEffect(id: "orbitSegmentedActivePill", in: pillNamespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    hoveredValue = hovering ? option.value : (hoveredValue == option.value ? nil : hoveredValue)
                }
            }
        }
        .padding(4)
        .background(OrbitColors.subtleWell(scheme), in: Capsule())
        .overlay {
            Capsule().strokeBorder(OrbitColors.hairline(scheme), lineWidth: 1)
        }
        .fixedSize()
    }
}

/// Standard `24×24` circular close / delete icon button (`#5E6472` default, `#D94343` bg + `#FFFFFF` icon on hover).
struct OrbitCloseCircleButton: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false
    let action: () -> Void
    let accessibilityLabel: String
    var helpText: String? = nil
    var symbol: String = "xmark"

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: OrbitIconScale.small, weight: .bold))
                .foregroundStyle(isHovering ? Color.white : OrbitColors.secondaryInk(scheme))
                .frame(width: 24, height: 24)
                .background(isHovering ? OrbitColors.danger(scheme) : Color.clear, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(OrbitMotion.resolve(systemReduceMotion: reduceMotion, kind: .quick), value: isHovering)
        .help(helpText ?? accessibilityLabel)
        .accessibilityLabel(accessibilityLabel)
    }
}
