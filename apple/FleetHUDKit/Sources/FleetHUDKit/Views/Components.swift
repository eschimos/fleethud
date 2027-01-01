import SwiftUI

public struct TelemetryLED: View {
    public let color: Color
    public let size: CGFloat
    public let pulse: Bool

    public init(color: Color, size: CGFloat = 8, pulse: Bool = false) {
        self.color = color
        self.size = size
        self.pulse = pulse
    }

    public var body: some View {
        ZStack {
            if pulse {
                Circle()
                    .fill(color.opacity(0.24))
                    .frame(width: size * 1.9, height: size * 1.9)
            }
            Circle()
                .fill(color)
                .frame(width: size, height: size)
        }
        .frame(width: size * 1.9, height: size * 1.9)
        .accessibilityHidden(true)
    }
}

public struct SegmentedMeterBar: View {
    public let percent: Double
    public let segments: Int
    public let tint: Color
    public let height: CGFloat
    public let decorative: Bool

    public init(
        percent: Double,
        segments: Int = 14,
        tint: Color? = nil,
        height: CGFloat = 7,
        decorative: Bool = false
    ) {
        self.percent = min(100, max(0, percent))
        self.segments = max(4, segments)
        self.tint = tint ?? SiennaTheme.fill(for: SiennaTheme.severity(forMeterPercent: percent))
        self.height = height
        self.decorative = decorative
    }

    public var body: some View {
        let filledCount = Int((percent / 100.0 * Double(segments)).rounded(.toNearestOrAwayFromZero))
        HStack(spacing: 2.5) {
            ForEach(0..<segments, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(index < filledCount ? tint : SiennaTheme.meterTrack)
                    .frame(height: height)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int(percent.rounded())) percent")
        .accessibilityHidden(decorative)
    }
}

public struct SparklineView: View {
    public let points: [Double]
    public let tint: Color

    public init(points: [Double], tint: Color = SiennaTheme.accent) {
        self.points = points
        self.tint = tint
    }

    public var body: some View {
        GeometryReader { proxy in
            let clean = points.isEmpty ? [0.0, 0.0] : points
            let maxVal = max(100.0, clean.max() ?? 100.0)
            let w = proxy.size.width
            let h = proxy.size.height
            let stepX = clean.count > 1 ? w / CGFloat(clean.count - 1) : w

            ZStack {
                Path { path in
                    for (idx, val) in clean.enumerated() {
                        let x = CGFloat(idx) * stepX
                        let y = h - (CGFloat(min(maxVal, max(0, val)) / maxVal) * (h - 4) + 2)
                        if idx == 0 {
                            path.move(to: CGPoint(x: x, y: h))
                            path.addLine(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                    path.addLine(to: CGPoint(x: w, y: h))
                    path.closeSubpath()
                }
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(0.24), tint.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                Path { path in
                    for (idx, val) in clean.enumerated() {
                        let x = CGFloat(idx) * stepX
                        let y = h - (CGFloat(min(maxVal, max(0, val)) / maxVal) * (h - 4) + 2)
                        if idx == 0 {
                            path.move(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

public struct MetricMicroTile: View {
    public let label: String
    public let value: String
    public let percent: Double?
    public let tint: Color?

    public init(label: String, value: String, percent: Double? = nil, tint: Color? = nil) {
        self.label = label
        self.value = value
        self.percent = percent
        self.tint = tint
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text(label)
                    .foregroundStyle(SiennaTheme.inkSecondary)
                Spacer(minLength: 2)
                Text(value)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(SiennaTheme.inkPrimary)
            }
            .font(.footnote)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            if let percent {
                SegmentedMeterBar(percent: percent, segments: 10, tint: tint, height: 5, decorative: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label) \(value)")
    }
}

public struct HostInstrumentRow: View {
    public let host: HostTelemetry
    public let rules: AlertRuleSet
    public let onSelect: () -> Void

    public init(host: HostTelemetry, rules: AlertRuleSet = .default, onSelect: @escaping () -> Void) {
        self.host = host
        self.rules = rules
        self.onSelect = onSelect
    }

    private var unitsLabel: String {
        if host.reachability == .offline { return "Units unverified" }
        switch host.unitsState {
        case .unsupported: return "Units not monitored"
        case .unavailable: return "Units unverified"
        case .verified:
            return host.failedUnits.isEmpty
                ? "Units clean"
                : "\(host.failedUnits.count) failed unit\(host.failedUnits.count == 1 ? "" : "s")"
        }
    }

    private var unitsIcon: String {
        if host.reachability == .offline || host.unitsState != .verified {
            return "questionmark.circle"
        }
        return host.failedUnits.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
    }

    private var unitsColor: Color {
        if host.reachability == .offline || host.unitsState != .verified {
            return SiennaTheme.inkSecondary
        }
        return host.failedUnits.isEmpty ? SiennaTheme.sage : SiennaTheme.crimson
    }

    private var backupIcon: String {
        switch host.backup.state {
        case .fresh: "externaldrive.badge.checkmark"
        case .stale: "externaldrive.badge.exclamationmark"
        case .failed: "externaldrive.badge.xmark"
        case .unknown: "externaldrive"
        }
    }

    public var body: some View {
        let severity = host.severity(rules: rules)
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 8) {
                    TelemetryLED(
                        color: SiennaTheme.fill(for: severity),
                        size: 8,
                        pulse: host.reachability == .online && severity == .healthy
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(host.name)
                            .font(.headline)
                            .foregroundStyle(SiennaTheme.inkPrimary)
                        Text("\(host.role) · \(host.reachability == .offline ? "Unreachable" : "Up \(host.formattedUptime)")")
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(host.reachability == .offline ? SiennaTheme.crimson : SiennaTheme.inkSecondary)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 8)
                    if host.reachability != .offline {
                        SparklineView(points: host.cpuHistory, tint: SiennaTheme.fill(for: severity))
                            .frame(width: 56, height: 24)
                    } else {
                        Text("Offline")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(SiennaTheme.crimson)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(SiennaTheme.crimson.opacity(0.12), in: Capsule())
                    }
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(SiennaTheme.inkSecondary)
                        .accessibilityHidden(true)
                }

                if host.reachability == .offline {
                    Text(host.errorMessage ?? "Collector heartbeat timed out.")
                        .font(.subheadline)
                        .foregroundStyle(SiennaTheme.inkBody)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: 16) {
                        MetricMicroTile(
                            label: "CPU",
                            value: "\(Int(host.cpuPercent.rounded()))%",
                            percent: host.cpuPercent,
                            tint: SiennaTheme.fill(for: rules.severity(forCPU: host.cpuPercent))
                        )
                        MetricMicroTile(
                            label: "RAM",
                            value: "\(Int(host.memoryPercent.rounded()))%",
                            percent: host.memoryPercent,
                            tint: SiennaTheme.fill(for: rules.severity(forRAM: host.memoryPercent))
                        )
                        MetricMicroTile(
                            label: "Disk",
                            value: "\(Int(host.diskPercent.rounded()))%",
                            percent: host.diskPercent,
                            tint: SiennaTheme.fill(for: rules.severity(forDisk: host.diskPercent))
                        )
                    }
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { statusLabels }
                    VStack(alignment: .leading, spacing: 4) { statusLabels }
                }
                .font(.footnote)
                .labelStyle(TightLabelStyle())
            }
            .padding(16)
            .siennaCard(
                fill: SiennaTheme.surface,
                borderColor: severity == .critical ? SiennaTheme.crimson.opacity(0.45) : SiennaTheme.hairline
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var statusLabels: some View {
        Label(unitsLabel, systemImage: unitsIcon)
            .foregroundStyle(unitsColor)
        Label("Backup \(host.backup.ageDescription())", systemImage: backupIcon)
            .foregroundStyle(
                host.backup.state == .stale ? SiennaTheme.amber :
                host.backup.state == .failed ? SiennaTheme.crimson : SiennaTheme.inkSecondary
            )
        if host.activeLaneCount > 0 {
            Label("\(host.activeLaneCount) lane\(host.activeLaneCount == 1 ? "" : "s")", systemImage: "arrow.triangle.branch")
                .monospacedDigit()
                .foregroundStyle(SiennaTheme.accentText)
        }
    }
}

/// An icon that belongs to its text, without the wide gap of the system label.
struct TightLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title.lineLimit(1)
        }
    }
}

public struct QuotaBurnCard: View {
    public let quota: QuotaAccount
    public let rules: AlertRuleSet

    public init(quota: QuotaAccount, rules: AlertRuleSet = .default) {
        self.quota = quota
        self.rules = rules
    }

    public var body: some View {
        let sev = quota.severity(rules: rules)
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(quota.accountLabel)
                        .font(.headline)
                        .foregroundStyle(SiennaTheme.inkPrimary)
                    Text("\(quota.planName) · \(quota.activeLanes) active lane\(quota.activeLanes == 1 ? "" : "s")")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(SiennaTheme.inkSecondary)
                }
                Spacer()
                Text("\(Int(quota.usedPercent.rounded()))%")
                    .font(.title2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(SiennaTheme.color(for: sev))
            }

            SegmentedMeterBar(
                percent: quota.usedPercent,
                segments: 20,
                tint: SiennaTheme.fill(for: sev),
                height: 8,
                decorative: true
            )

            HStack {
                Label("Resets in \(quota.resetCountdown())", systemImage: "clock")
                    .labelStyle(TightLabelStyle())
                    .foregroundStyle(SiennaTheme.inkBody)
                Spacer()
                if let runway = quota.estimatedRunwayHours {
                    Text(String(format: "%.1f h left at %.0f%%/h", runway, quota.burnRatePerHour))
                        .foregroundStyle(SiennaTheme.inkSecondary)
                }
            }
            .font(.footnote.monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .padding(16)
        .siennaCard(
            fill: SiennaTheme.surface,
            borderColor: sev == .critical ? SiennaTheme.crimson.opacity(0.45) : SiennaTheme.hairline
        )
    }
}

public struct AgentLaneRow: View {
    public let lane: AgentLane
    public let compact: Bool
    public let onOpenT3: (AgentLane) -> Void

    public init(lane: AgentLane, compact: Bool = false, onOpenT3: @escaping (AgentLane) -> Void) {
        self.lane = lane
        self.compact = compact
        self.onOpenT3 = onOpenT3
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 12) {
            HStack(alignment: .center, spacing: 8) {
                TelemetryLED(
                    color: SiennaTheme.fill(for: lane.severity),
                    size: 7,
                    pulse: lane.state == .running
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(lane.title)
                        .font(compact ? .caption.weight(.bold) : .headline)
                        .foregroundStyle(SiennaTheme.inkPrimary)
                        .lineLimit(compact ? 1 : 2)
                    Text(lane.contextLine)
                        .font(compact ? .caption2 : .subheadline)
                        .foregroundStyle(SiennaTheme.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                // Sessions started outside T3 Code have no thread to open.
                if lane.t3DeepLink != nil {
                    Button {
                        onOpenT3(lane)
                    } label: {
                        HStack(spacing: 4) {
                            Text("Open")
                            Image(systemName: "arrow.up.right")
                        }
                        .font(compact ? .caption2.weight(.semibold) : .subheadline.weight(.semibold))
                        .foregroundStyle(SiennaTheme.accentText)
                        .padding(.horizontal, compact ? 10 : 16)
                        .frame(minHeight: compact ? 28 : 44)
                        .background(SiennaTheme.accent.opacity(0.12), in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open \(lane.title) in T3 Code")
                }
            }

            HStack(spacing: 12) {
                Text(lane.state.label)
                    .foregroundStyle(SiennaTheme.inkBody)

                if let pr = lane.prNumber {
                    Text("PR #\(String(pr))")
                        .monospacedDigit()
                        .foregroundStyle(SiennaTheme.inkPrimary)
                }

                // A PR whose checks were never read must not claim "No PR".
                if lane.prNumber == nil || lane.prCheckState != .none {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(SiennaTheme.color(for: lane.prCheckState))
                            .frame(width: 6, height: 6)
                            .accessibilityHidden(true)
                        Text(lane.prCheckState.label)
                            .foregroundStyle(SiennaTheme.color(for: lane.prCheckState))
                    }
                }

                Spacer(minLength: 0)

                Text(lane.updatedAt.formatted(.relative(presentation: .named)))
                    .monospacedDigit()
                    .foregroundStyle(SiennaTheme.inkSecondary)
            }
            .font(compact ? .caption2 : .footnote)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .padding(compact ? 12 : 16)
        .siennaCard(
            cornerRadius: compact ? 12 : 20,
            fill: compact ? SiennaTheme.surfacePure : SiennaTheme.surface,
            borderColor: lane.severity == .critical ? SiennaTheme.crimson.opacity(0.45) : SiennaTheme.hairline
        )
    }
}

public struct AlertBannerCard: View {
    public let alerts: [FleetAlert]
    public let onSelectAlert: ((FleetAlert) -> Void)?
    @State private var expanded = false

    public init(alerts: [FleetAlert], onSelectAlert: ((FleetAlert) -> Void)? = nil) {
        self.alerts = alerts
        self.onSelectAlert = onSelectAlert
    }

    public var body: some View {
        if let first = alerts.first {
            VStack(alignment: .leading, spacing: 12) {
                Button {
                    if alerts.count > 1 {
                        withAnimation(.easeOut(duration: 0.18)) {
                            expanded.toggle()
                        }
                    } else {
                        onSelectAlert?(first)
                    }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Image(systemName: first.severity == .critical ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                            .font(.subheadline)
                            .foregroundStyle(SiennaTheme.color(for: first.severity))
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(first.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(SiennaTheme.inkPrimary)
                                if alerts.count > 1 {
                                    Spacer(minLength: 8)
                                    Text(expanded ? "Hide" : "\(alerts.count - 1) more")
                                        .font(.footnote.weight(.semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(SiennaTheme.color(for: first.severity))
                                }
                            }
                            Text(first.detail)
                                .font(.footnote)
                                .foregroundStyle(SiennaTheme.inkBody)
                                .lineLimit(expanded ? 4 : 2)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if expanded && alerts.count > 1 {
                    Divider().overlay(SiennaTheme.hairline)
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(alerts.dropFirst()) { alert in
                            Button {
                                onSelectAlert?(alert)
                            } label: {
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Circle()
                                        .fill(SiennaTheme.fill(for: alert.severity))
                                        .frame(width: 8, height: 8)
                                        .frame(width: 16)
                                        .accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(alert.title)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(SiennaTheme.inkPrimary)
                                        Text(alert.detail)
                                            .font(.footnote)
                                            .foregroundStyle(SiennaTheme.inkSecondary)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .siennaCard(
                fill: SiennaTheme.color(for: first.severity).opacity(0.10),
                borderColor: SiennaTheme.color(for: first.severity).opacity(0.35)
            )
        }
    }
}
