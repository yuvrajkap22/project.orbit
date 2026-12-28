import SwiftUI

/// Brand-aligned flat capsule dropdown button matching the `Orbit Bento` identity
/// (`#F5F6FA` subtle surface, `1px` hairline, monospaced value, zero default macOS grey/purple chrome).
struct OrbitPillMenu<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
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
            HStack(spacing: 6) {
                Text(label)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(isDisabled ? OrbitColors.tertiaryInk(scheme) : OrbitColors.primaryInk(scheme))
                    .monospacedDigit()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(isDisabled ? OrbitColors.tertiaryInk(scheme) : OrbitColors.secondaryInk(scheme))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(OrbitColors.subtleWell(scheme), in: Capsule())
            .overlay {
                Capsule().stroke(OrbitColors.hairline(scheme), lineWidth: 1)
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.6 : 1.0)
        .fixedSize()
    }
}

/// Brand-aligned segmented capsule selector with gliding `matchedGeometryEffect` active ink pill
/// (`#11131A` light / `#FFFFFF` dark), matching the top `System | Monitor` pill switcher.
struct OrbitSegmentedPills<Selection: Hashable>: View {
    struct Option: Identifiable {
        let value: Selection
        let label: String
        var id: Selection { value }
    }

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var pillNamespace

    @Binding var selection: Selection
    let options: [Option]

    init(selection: Binding<Selection>, options: [(Selection, String)]) {
        self._selection = selection
        self.options = options.map { Option(value: $0.0, label: $0.1) }
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let isSelected = selection == option.value
                Button {
                    if reduceMotion {
                        selection = option.value
                    } else {
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) {
                            selection = option.value
                        }
                    }
                } label: {
                    Text(option.label)
                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? OrbitColors.onInkPill(scheme) : OrbitColors.secondaryInk(scheme))
                        .lineLimit(1)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5.5)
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
            }
        }
        .padding(3)
        .background(OrbitColors.subtleWell(scheme), in: Capsule())
        .overlay {
            Capsule().stroke(OrbitColors.hairline(scheme), lineWidth: 1)
        }
        .fixedSize()
    }
}
