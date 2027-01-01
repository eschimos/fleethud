import SwiftUI

public struct FleetDashboardView: View {
    @Bindable public var store: FleetStore
    private let pro: ProStore
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var laneFilter: LaneFilter = .all
    @State private var tokenDraft: String = ""
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .light

    public init(store: FleetStore, pro: ProStore) {
        self.store = store
        self.pro = pro
    }

    private enum LaneFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case running = "Running"
        case attention = "Attention"

        var id: String { rawValue }
    }

    public var body: some View {
        TabView(selection: $store.selectedTab) {
            page(.fleet) { fleetTab }
            page(.quotas) { quotasTab }
            page(.lanes) { lanesTab }
            page(.settings) { sourceTab }
        }
        .tint(SiennaTheme.accent)
        .sensoryFeedback(.selection, trigger: laneFilter)
        .sensoryFeedback(.selection, trigger: appearance)
        .sensoryFeedback(trigger: store.overallSeverity) { _, severity in
            switch severity {
            case .healthy: .success
            case .warning: .warning
            case .critical: .error
            }
        }
        .fleetAppearance()
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .snappy, value: store.toastMessage)
        .sheet(isPresented: Binding(
            get: { store.selectedHost != nil },
            set: { if !$0 { store.selectedHostId = nil } }
        )) {
            if let host = store.selectedHost {
                HostDetailView(
                    host: host,
                    lanes: store.snapshot.lanes.filter { $0.hostId == host.id },
                    rules: store.alertRules,
                    onOpenT3: openT3Lane,
                    onDismiss: { store.selectedHostId = nil }
                )
            }
        }
        .task {
            store.startPolling()
            await pro.run()
        }
    }

    private func page(_ tab: FleetTab, @ViewBuilder content: () -> some View) -> some View {
        NavigationStack {
            content()
                .background(SiennaTheme.canvas)
                .overlay(alignment: .bottom) { toast }
                .navigationTitle(tab.rawValue)
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        sourceMenu
                        Button {
                            Task { await store.refresh() }
                        } label: {
                            Label("Refresh telemetry", systemImage: "arrow.clockwise")
                        }
                        .disabled(store.isRefreshing)
                    }
                }
        }
        .tag(tab)
        .tabItem { Label(tab.rawValue, systemImage: tab.systemImage) }
    }

    private var sourceMenu: some View {
        Menu {
            Section("Demo scenarios") {
                ForEach(FleetScenario.allCases) { scenario in
                    Button {
                        store.selectScenario(scenario)
                    } label: {
                        Label(scenario.rawValue, systemImage: scenarioIcon(scenario))
                    }
                }
            }
            Section("Live sources") {
                Button {
                    store.useLiveLocalMac()
                } label: {
                    Label("This device", systemImage: "desktopcomputer")
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(shortSourceLabel)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .fixedSize()
        }
        .accessibilityLabel("Source: \(shortSourceLabel)")
    }

    @ViewBuilder
    private var toast: some View {
        if let message = store.toastMessage {
            Text(message)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SiennaTheme.canvas)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(SiennaTheme.inkPrimary, in: Capsule())
                .padding(16)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func sectionHeader(_ title: String, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.headline)
                .foregroundStyle(SiennaTheme.inkPrimary)
            Spacer()
            Text(detail)
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(SiennaTheme.inkSecondary)
        }
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var fleetTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let error = store.lastErrorMessage {
                    errorBanner(error)
                }

                summaryStrip

                if !store.activeAlerts.isEmpty {
                    AlertBannerCard(alerts: store.activeAlerts) { alert in
                        if store.snapshot.hosts.contains(where: { $0.id == alert.sourceId }) {
                            store.selectedHostId = alert.sourceId
                        } else if store.snapshot.quotas.contains(where: { $0.id == alert.sourceId }) {
                            store.selectedTab = .quotas
                        } else if store.snapshot.lanes.contains(where: { $0.id == alert.sourceId }) {
                            store.selectedTab = .lanes
                        }
                    }
                }

                if store.snapshot.hosts.isEmpty {
                    ContentUnavailableView {
                        Label(store.isRefreshing ? "Connecting…" : "No machines yet", systemImage: "server.rack")
                    } description: {
                        Text("Watch this device, explore the demo fleet, or connect a read-only collector in Source.")
                    } actions: {
                        Button("Use this device") { store.useLiveLocalMac() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                        Button("Try the demo fleet") { store.selectScenario(.healthy) }
                            .controlSize(.large)
                    }
                } else {
                    sectionHeader("Machines", "\(store.snapshot.onlineHostCount) of \(store.snapshot.hosts.count) online")
                    ForEach(store.snapshot.hosts) { host in
                        HostInstrumentRow(host: host, rules: store.alertRules) {
                            store.selectedHostId = host.id
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .refreshable {
            await store.refresh()
        }
    }

    private var quotasTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if store.snapshot.quotas.isEmpty {
                    emptyState(
                        "No quotas yet",
                        systemImage: "gauge.with.needle",
                        detail: "Quotas come from fleethud-agent. Set \"fleethud-agent claude-statusline\" as your Claude Code status line, or list codexHomes in the fleet file, then connect to its /v1/fleet endpoint."
                    )
                } else {
                    sectionHeader("Subscriptions", "\(store.snapshot.quotas.count) pools")
                    ForEach(store.snapshot.quotas) { quota in
                        QuotaBurnCard(quota: quota, rules: store.alertRules)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .refreshable {
            await store.refresh()
        }
    }

    private var lanesTab: some View {
        let filtered = store.snapshot.lanes.filter { lane in
            switch laneFilter {
            case .all: true
            case .running: lane.state == .running
            case .attention: lane.severity != .healthy
            }
        }

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Lane filter", selection: $laneFilter) {
                    ForEach(LaneFilter.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                if filtered.isEmpty {
                    emptyState(
                        "No lanes here",
                        systemImage: "arrow.triangle.branch",
                        detail: "Claude Code sessions appear here once \"fleethud-agent claude-statusline\" is your status line. Sessions started in T3 Code open with one tap."
                    )
                } else {
                    ForEach(filtered) { lane in
                        AgentLaneRow(lane: lane, compact: false, onOpenT3: openT3Lane)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .refreshable {
            await store.refresh()
        }
    }

    private var sourceTab: some View {
        Form {
            Group {
                Section("Appearance") {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(AppAppearance.allCases) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                ProSettingsSection(
                    name: "FleetHUD",
                    site: URL(string: "https://fleethud.ichimlabs.com/#pro")!,
                    store: pro
                )

                Section {
                    sourceRow(
                        "This device",
                        detail: "Real CPU, memory, swap, disk and uptime. Read-only.",
                        isSelected: store.sourceMode == .liveLocalMac
                    ) {
                        store.useLiveLocalMac()
                        store.showToast("Now watching this device")
                    }
                    ForEach(FleetScenario.allCases) { scenario in
                        sourceRow(
                            "Demo: \(scenario.rawValue)",
                            detail: scenario.subtitle,
                            isSelected: store.sourceMode == .demo(scenario)
                        ) {
                            store.selectScenario(scenario)
                            store.showToast("Loaded \(scenario.rawValue)")
                        }
                    }
                } header: {
                    Text("Source")
                }

                collectorSection
                thresholdsSection
            }
            .listRowBackground(SiennaTheme.surface)
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        #if os(iOS)
        .scrollDismissesKeyboard(.interactively)
        #endif
    }

    private func sourceRow(_ title: String, detail: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .foregroundStyle(SiennaTheme.inkPrimary)
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(SiennaTheme.inkSecondary)
                }
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(SiennaTheme.accentText)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var collectorSection: some View {
        Section {
            TextField("Address", text: $store.collectorURLText, prompt: Text(verbatim: "https://host/v1/fleet"))
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .keyboardType(.URL)
                .textContentType(.URL)
                #endif
                .autocorrectionDisabled()

            HStack(spacing: 12) {
                SecureField("Token", text: $tokenDraft, prompt: Text(store.hasStoredToken ? "Paste a new token" : "Bearer token"))
                Button("Save") {
                    store.saveBearerToken(tokenDraft)
                    tokenDraft = ""
                }
                .buttonStyle(.borderless)
                .disabled(tokenDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }

            if store.hasStoredToken {
                Button("Remove saved token", role: .destructive) {
                    store.clearBearerToken()
                }
            }

            Button(store.isRefreshing ? "Connecting…" : "Connect") {
                store.connectCollector(urlString: store.collectorURLText)
            }
            .fontWeight(.semibold)
            .foregroundStyle(SiennaTheme.accentText)
            .disabled(store.isRefreshing)
        } header: {
            Text("Collector")
        } footer: {
            if let error = store.lastErrorMessage {
                Text(error).foregroundStyle(SiennaTheme.crimson)
            } else if case .remoteCollector = store.sourceMode, !store.isRefreshing {
                Text("Connected. \(store.snapshot.hosts.count) host\(store.snapshot.hosts.count == 1 ? "" : "s") loaded.")
                    .foregroundStyle(SiennaTheme.sage)
            } else {
                Text("FleetHUD Cloud or your own hub. Access is read-only, and the token stays in the Keychain.")
            }
        }
    }

    private var thresholdsSection: some View {
        Section {
            threshold("CPU warning", value: $store.alertRules.cpuWarningPercent, in: 50...99, step: 5)
            threshold("Memory critical", value: $store.alertRules.ramCriticalPercent, in: 75...99, step: 1)
            threshold("Swap warning", value: $store.alertRules.swapWarningPercent, in: 30...95, step: 5)
            threshold("Disk critical", value: $store.alertRules.diskCriticalPercent, in: 75...99, step: 1)
            threshold("Quota critical", value: $store.alertRules.quotaCriticalPercent, in: 70...99, step: 5)
        } header: {
            Text("Alert thresholds")
        } footer: {
            if store.rulesSyncedFromCloud {
                Text("Synced from FleetHUD Cloud.")
            }
        }
    }

    private func threshold(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>, step: Double) -> some View {
        Stepper(value: value, in: range, step: step) {
            LabeledContent(title) {
                Text("\(Int(value.wrappedValue))%").monospacedDigit()
            }
        }
    }

    private var summaryStrip: some View {
        let peakQuota = store.snapshot.quotas.map(\.usedPercent).max() ?? 0
        let hostsTint: Color = {
            if store.snapshot.hosts.isEmpty { return SiennaTheme.inkSecondary }
            return store.snapshot.onlineHostCount == store.snapshot.hosts.count ? SiennaTheme.sage : SiennaTheme.crimson
        }()
        return HStack(spacing: 12) {
            summaryTile(
                title: "Online",
                value: "\(store.snapshot.onlineHostCount) of \(store.snapshot.hosts.count)",
                tint: hostsTint
            )
            summaryTile(
                title: "Peak quota",
                value: store.snapshot.quotas.isEmpty ? "None" : "\(Int(peakQuota.rounded()))%",
                tint: store.snapshot.quotas.isEmpty
                    ? SiennaTheme.inkSecondary
                    : SiennaTheme.color(for: SiennaTheme.severity(forMeterPercent: peakQuota))
            )
            summaryTile(
                title: "Lanes",
                value: "\(store.snapshot.runningLaneCount) active",
                tint: SiennaTheme.accentText
            )
        }
    }

    private func summaryTile(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(SiennaTheme.inkSecondary)
            Text(value)
                .font(.headline)
                .monospacedDigit()
                .foregroundStyle(tint)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .siennaCard(cornerRadius: 16)
        .accessibilityElement(children: .combine)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: "wifi.slash")
                .foregroundStyle(SiennaTheme.crimson)
                .accessibilityHidden(true)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(SiennaTheme.inkPrimary)
            Spacer()
        }
        .padding(16)
        .siennaCard(fill: SiennaTheme.crimson.opacity(0.10), borderColor: SiennaTheme.crimson.opacity(0.4))
    }

    private func emptyState(_ title: String, systemImage: String, detail: String) -> some View {
        ContentUnavailableView(title, systemImage: systemImage, description: Text(detail))
            .padding(.top, 32)
    }

    private var shortSourceLabel: String {
        switch store.sourceMode {
        case .demo(let scenario): scenario.rawValue
        case .liveLocalMac: "This device"
        case .remoteCollector: "Collector"
        }
    }

    private func scenarioIcon(_ scenario: FleetScenario) -> String {
        switch scenario {
        case .healthy: "checkmark.circle"
        case .quotaPressure: "flame"
        case .degradedOffline: "exclamationmark.triangle"
        }
    }

    private func openT3Lane(_ lane: AgentLane) {
        guard let url = lane.t3DeepLink, DeepLinkBuilder.isAllowedScheme(url) else {
            store.showToast("Invalid T3 link for \(lane.title)")
            return
        }
        openURL(url)
        store.showToast("Opening \(lane.repo) in T3 Code")
    }
}
