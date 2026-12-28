import SwiftUI
import OrbitCore

struct ProcessMonitorSection: View {
    @EnvironmentObject private var model: OrbitAppModel
    @Environment(\.colorScheme) private var scheme

    @State private var query = ""
    @State private var sortField: ProcessSortField = .cpu
    @State private var sortAscending = false
    @State private var inspectedProcess: ProcessRecord?
    @State private var pendingTermination: (process: ProcessRecord, force: Bool)?

    private var filteredProcesses: [ProcessRecord] {
        let filtered = model.processes.filter { proc in
            query.isEmpty
                || proc.name.localizedCaseInsensitiveContains(query)
                || "\(proc.id)".contains(query)
                || (proc.bundleIdentifier?.localizedCaseInsensitiveContains(query) ?? false)
        }
        return ProcessCPUMath.sort(filtered, by: sortField, ascending: sortAscending)
    }

    var body: some View {
        OrbitGroupedSection {
            VStack(alignment: .leading, spacing: OrbitTheme.Spacing.standard) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: OrbitTheme.Spacing.compact) {
                            OrbitRowIcon(
                                systemName: "list.bullet.rectangle.portrait",
                                tint: OrbitColors.primaryInk(scheme),
                                pointSize: 13.5
                            )
                            Text("Processes")
                                .font(OrbitTypography.sectionTitle)
                                .foregroundStyle(OrbitColors.primaryInk(scheme))
                        }
                        Text("\(OrbitFormat.count(filteredProcesses.count, singular: "user-accessible process", plural: "user-accessible processes")) · CPU% relative to 1 core")
                            .font(OrbitTypography.caption)
                            .foregroundStyle(OrbitColors.secondaryInk(scheme))
                            .monospacedDigit()
                    }
                    Spacer()
                    Picker("Sort", selection: $sortField) {
                        ForEach(ProcessSortField.allCases) { field in
                            Text(field.rawValue).tag(field)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 296)

                    Button {
                        sortAscending.toggle()
                    } label: {
                        Image(systemName: sortAscending ? "arrow.up" : "arrow.down")
                            .font(.system(size: 11.5, weight: .semibold))
                            .frame(width: 14, height: 14)
                    }
                    .buttonStyle(OrbitSecondaryButtonStyle())
                    .accessibilityLabel(sortAscending ? "Sort ascending" : "Sort descending")
                }

                HStack(spacing: OrbitTheme.Spacing.compact) {
                    OrbitRowIcon(systemName: "magnifyingglass", tint: OrbitColors.secondaryInk(scheme), pointSize: 12.5, slotWidth: 16)
                    TextField("Search process name, bundle ID, or PID", text: $query)
                        .textFieldStyle(.plain)
                        .font(OrbitTypography.body)
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear process search")
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6.5)
                .background(OrbitColors.subtleWell(scheme), in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.button, style: .continuous))

                if filteredProcesses.isEmpty {
                    OrbitEmptyState(
                        symbol: "magnifyingglass",
                        title: query.isEmpty ? "Waiting for process sample" : "No matching processes",
                        message: query.isEmpty
                            ? "Orbit samples user-owned processes via libproc on the next tick."
                            : "No processes match “\(query)”."
                    )
                } else {
                    // Column header
                    HStack(spacing: 10) {
                        Text("PROCESS").frame(maxWidth: .infinity, alignment: .leading)
                        Text("PID").frame(width: 56, alignment: .trailing)
                        Text("STATUS").frame(width: 68, alignment: .center)
                        Text("CPU").frame(width: 68, alignment: .trailing)
                        Text("MEMORY").frame(width: 78, alignment: .trailing)
                        Text("ACTIONS").frame(width: 96, alignment: .trailing)
                    }
                    .font(OrbitTypography.eyebrow)
                    .tracking(0.8)
                    .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                    .padding(.horizontal, 8)

                    Divider().overlay(OrbitColors.hairline(scheme))

                    LazyVStack(spacing: 4) {
                        ForEach(filteredProcesses.prefix(60)) { proc in
                            ProcessRowView(
                                process: proc,
                                onInspect: { inspectedProcess = proc },
                                onActivate: { model.activateProcess(proc) },
                                onTerminate: { force in pendingTermination = (proc, force) }
                            )
                        }
                    }

                    if filteredProcesses.count > 60 {
                        Text("Showing top 60 of \(OrbitFormat.count(filteredProcesses.count, singular: "matching process", plural: "matching processes")). Use search or sorting to narrow results.")
                            .font(OrbitTypography.caption)
                            .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                            .padding(.top, 4)
                    }
                }
            }
            .padding(18)
        }
        .sheet(item: $inspectedProcess) { proc in
            ProcessDetailSheet(process: proc) { force in
                inspectedProcess = nil
                pendingTermination = (proc, force)
            } onActivate: {
                model.activateProcess(proc)
            }
            .environmentObject(model)
        }
        .confirmationDialog(
            pendingTermination.map { $0.force ? "Force quit \($0.process.name)?" : "Quit \($0.process.name)?" } ?? "",
            isPresented: Binding(get: { pendingTermination != nil }, set: { if !$0 { pendingTermination = nil } }),
            titleVisibility: .visible
        ) {
            if let target = pendingTermination {
                Button(target.force ? "Force Quit (SIGKILL)" : "Quit (SIGTERM)", role: .destructive) {
                    model.terminateProcess(target.process, force: target.force)
                    pendingTermination = nil
                }
                if !target.force {
                    Button("Force Quit instead", role: .destructive) {
                        model.terminateProcess(target.process, force: true)
                        pendingTermination = nil
                    }
                }
                Button("Cancel", role: .cancel) {
                    pendingTermination = nil
                }
            }
        } message: {
            if let target = pendingTermination {
                Text("PID \(target.process.id) will be asked to exit. Unsaved work in that process may be lost.")
            }
        }
    }
}

private struct ProcessRowView: View {
    @Environment(\.colorScheme) private var scheme
    @State private var isHovering = false
    let process: ProcessRecord
    let onInspect: () -> Void
    let onActivate: () -> Void
    let onTerminate: (Bool) -> Void

    private var icon: NSImage? {
        ProcessActionService.icon(for: process.id)
    }

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: OrbitTheme.Spacing.compact) {
                Group {
                    if let icon {
                        Image(nsImage: icon).resizable().scaledToFit()
                    } else {
                        Image(systemName: "gearshape.2")
                            .font(.system(size: 12.5))
                            .foregroundStyle(OrbitColors.tertiaryInk(scheme))
                    }
                }
                .frame(width: 18, height: 18)

                VStack(alignment: .leading, spacing: 1) {
                    Text(process.name)
                        .font(OrbitTypography.subheadline.weight(.medium))
                        .foregroundStyle(OrbitColors.primaryInk(scheme))
                        .lineLimit(1)
                    if process.isCurrentProcess {
                        Text("Orbit (current)")
                            .font(.system(size: 9.5))
                            .foregroundStyle(OrbitColors.accent(scheme))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("\(process.id)")
                .font(OrbitTypography.monoValue)
                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                .monospacedDigit()
                .frame(width: 56, alignment: .trailing)

            Text(process.status.rawValue)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(process.status == .running ? OrbitColors.accent(scheme) : OrbitColors.secondaryInk(scheme))
                .lineLimit(1)
                .frame(width: 68, alignment: .center)

            Text(String(format: "%.1f%%", process.cpuPercent))
                .font(OrbitTypography.monoValue)
                .foregroundStyle(process.cpuPercent >= 25 ? OrbitColors.warning(scheme) : OrbitColors.primaryInk(scheme))
                .monospacedDigit()
                .frame(width: 68, alignment: .trailing)

            Text(OrbitFormat.memoryBytes(process.memoryBytes))
                .font(OrbitTypography.monoValue)
                .foregroundStyle(OrbitColors.primaryInk(scheme))
                .monospacedDigit()
                .frame(width: 78, alignment: .trailing)

            HStack(spacing: 2) {
                Button(action: onInspect) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 12.5))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .foregroundStyle(OrbitColors.secondaryInk(scheme))
                .help("Inspect process")
                .accessibilityLabel("Inspect \(process.name)")

                if process.isRegularApp {
                    Button(action: onActivate) {
                        Image(systemName: "arrow.up.forward.app")
                            .font(.system(size: 12.5))
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(OrbitColors.secondaryInk(scheme))
                    .help("Bring app to front")
                    .accessibilityLabel("Open \(process.name)")
                }

                if !process.isProtected {
                    Button {
                        onTerminate(false)
                    } label: {
                        Image(systemName: "xmark.circle")
                            .font(.system(size: 12.5))
                            .foregroundStyle(OrbitColors.danger(scheme))
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .help("Terminate process (asks confirmation)")
                    .accessibilityLabel("Quit \(process.name)")
                }
            }
            .frame(width: 96, alignment: .trailing)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            isHovering
                ? OrbitColors.subtleWell(scheme).opacity(0.9)
                : OrbitColors.subtleWell(scheme).opacity(0.32),
            in: RoundedRectangle(cornerRadius: OrbitTheme.Radius.button, style: .continuous)
        )
        .onHover { isHovering = $0 }
    }
}

private struct ProcessDetailSheet: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    let process: ProcessRecord
    let onTerminate: (Bool) -> Void
    let onActivate: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Group {
                    if let icon = ProcessActionService.icon(for: process.id) {
                        Image(nsImage: icon).resizable().scaledToFit()
                    } else {
                        OrbitIconBadge(systemName: "gearshape.2", tint: OrbitColors.signal(scheme), size: 42)
                    }
                }
                .frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(process.name).font(OrbitTypography.sectionTitle).foregroundStyle(OrbitColors.primaryInk(scheme))
                    Text(process.bundleIdentifier ?? "Background / command-line process")
                        .font(OrbitTypography.caption)
                        .foregroundStyle(OrbitColors.secondaryInk(scheme))
                }
                Spacer()
                OrbitPill(title: process.status.rawValue, tint: OrbitColors.accent(scheme))
            }

            OrbitCard(variant: .subtle, padding: 14) {
                VStack(spacing: 8) {
                    LabeledContent("PID", value: "\(process.id)")
                    LabeledContent("CPU (single-core scale)", value: String(format: "%.1f%%", process.cpuPercent))
                    LabeledContent("Resident memory", value: OrbitFormat.memoryBytes(process.memoryBytes))
                    LabeledContent("Threads", value: "\(process.threadCount)")
                    LabeledContent("Protected", value: process.isProtected ? "Yes" : "No")
                }
                .font(OrbitTypography.subheadline)
            }

            HStack {
                if process.isRegularApp {
                    Button("Open App") { onActivate() }
                        .buttonStyle(OrbitSecondaryButtonStyle())
                }
                Spacer()
                if !process.isProtected {
                    Button("Quit…") { onTerminate(false) }
                        .buttonStyle(OrbitDestructiveButtonStyle())
                    Button("Force Quit…") { onTerminate(true) }
                        .buttonStyle(OrbitDestructiveButtonStyle())
                }
                Button("Done") { dismiss() }
                    .buttonStyle(OrbitPrimaryButtonStyle())
            }
        }
        .padding(24)
        .frame(width: 440)
        .background(OrbitColors.windowCanvas(scheme))
    }
}
