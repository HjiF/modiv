import AppKit
import ModivBrokers
import ModivCore
import SwiftUI

/// Stage 2B Flagship #12 Studio Module (`modiv.devports`).
@MainActor
public struct DevOpsFlagshipModule: FlagshipStudioModule {
    public static let pluginID: String = FlagshipCatalog.devportsID

    public init() {}

    public func makeHubStudioView(
        host: PluginHost,
        appState: ModivAppState,
        availableWidth: CGFloat
    ) -> AnyView {
        AnyView(
            DevOpsHubStudioView(
                store: DevOpsStudioStore.shared,
                host: host,
                appState: appState,
                availableWidth: availableWidth
            )
        )
    }

    public func makePopoverCompactView(
        host: PluginHost,
        appState: ModivAppState
    ) -> AnyView {
        AnyView(
            DevOpsPopoverCompactView(
                store: DevOpsStudioStore.shared,
                host: host,
                appState: appState
            )
        )
    }

    public func liveMenuBarSummary() -> String {
        let ports = DevOpsStudioStore.shared.listeningPorts.count
        let dk = DevOpsStudioStore.shared.dockerSnapshot
        if dk.isReachable {
            return "Port \(ports) · Dk \(dk.runningCount)"
        }
        return "Port \(ports)"
    }

    public func estimatedMemoryBytes() -> UInt64 {
        let count = DevOpsStudioStore.shared.listeningPorts.count
            + DevOpsStudioStore.shared.openSockets.count
            + DevOpsStudioStore.shared.dockerSnapshot.containers.count
        return UInt64(max(96 * 1024, count * 512))
    }

    public func activate(host: PluginHost) {
        DevOpsStudioStore.shared.activate(host: host)
    }

    public func suspend() {
        DevOpsStudioStore.shared.suspend()
    }

    public func teardown() {
        DevOpsStudioStore.shared.teardown()
    }
}

// MARK: - Tabs & Store

enum DevOpsStudioTab: String, CaseIterable, Hashable {
    case ports
    case docker
    case homebrew
    case sockets

    func label(isKo: Bool) -> String {
        switch self {
        case .ports: return isKo ? "로컬 포트 · Git" : "Local Ports & Git"
        case .docker: return isKo ? "Docker · OrbStack" : "Docker & OrbStack"
        case .homebrew: return isKo ? "Homebrew 서비스" : "Homebrew Services"
        case .sockets: return isKo ? "열린 소켓 · 아웃바운드" : "Sockets & Outbound"
        }
    }
}

@MainActor
final class DevOpsStudioStore: ObservableObject {
    static let shared = DevOpsStudioStore()

    @Published var selectedTab: DevOpsStudioTab = .ports
    @Published var searchQuery: String = ""
    @Published var ownedPortsOnly: Bool = false
    @Published var outboundSocketsOnly: Bool = true
    @Published var isRefreshing: Bool = false

    @Published var listeningPorts: [ListeningPortEntry] = []
    @Published var openSockets: [ProcessSocketConnection] = []
    @Published var dockerSnapshot: DockerSnapshot = .offline()
    @Published var brewSnapshot: HomebrewServicesSnapshot = HomebrewServicesSnapshot(brewAvailable: false, brewPath: nil, services: [], error: nil)
    @Published var favoriteRepos: [GitRepoStatus] = []
    @Published var watchedRepoPaths: [String] = []

    // Docker live logs viewer
    @Published var activeLogContainer: DockerContainerInfo? = nil
    @Published var containerLogs: [String] = []
    @Published var isLoadingLogs: Bool = false

    private weak var boundHost: PluginHost?
    private var isActive: Bool = false

    private init() {}

    func activate(host: PluginHost) {
        boundHost = host
        loadPreferences(from: host)
        isActive = true
        DemandDrivenScheduler.shared.unregister(owner: FlagshipCatalog.devportsID)
        DemandDrivenScheduler.shared.register(
            owner: FlagshipCatalog.devportsID,
            tier: .foreground,
            interval: 6.0,
            tolerance: 1.0
        ) { [weak self] in
            Task { @MainActor [weak self] in
                self?.refreshSocketsAndDocker()
            }
        }
        refreshAll()
    }

    func suspend() {
        isActive = false
        DemandDrivenScheduler.shared.unregister(owner: FlagshipCatalog.devportsID)
    }

    func teardown() {
        isActive = false
        DemandDrivenScheduler.shared.unregister(owner: FlagshipCatalog.devportsID)
        listeningPorts = []
        openSockets = []
        dockerSnapshot = .offline()
        brewSnapshot = HomebrewServicesSnapshot(brewAvailable: false, brewPath: nil, services: [], error: nil)
        favoriteRepos = []
        activeLogContainer = nil
        containerLogs = []
        boundHost = nil
    }

    func ensureActivated(host: PluginHost) {
        if !isActive || boundHost !== host {
            activate(host: host)
        }
    }

    func refreshAll() {
        guard !isRefreshing else { return }
        isRefreshing = true
        let repoPaths = watchedRepoPaths

        Task.detached(priority: .userInitiated) {
            let sockPair = DevOpsBroker.shared.enumerateSocketsViaLibproc(resolveGitContext: true)
            let ports = sockPair.listening.isEmpty ? DevOpsBroker.shared.listListeningPorts() : sockPair.listening
            let sockets = sockPair.connections
            let docker = DockerSocketClient.shared.snapshot()
            let brew = DevOpsBroker.shared.listHomebrewServices()

            // Merge watched repos + active port CWD git roots
            var candidatePaths = repoPaths
            for p in ports where !p.cwd.isEmpty && !p.gitRoot.isEmpty {
                if !candidatePaths.contains(p.cwd) {
                    candidatePaths.append(p.cwd)
                }
            }
            var repos: [GitRepoStatus] = []
            var seenNames = Set<String>()
            for path in candidatePaths.prefix(12) {
                if let st = DevOpsBroker.shared.inspectGitRepository(at: path),
                   !seenNames.contains(st.path) {
                    seenNames.insert(st.path)
                    repos.append(st)
                }
            }

            let finalRepos = repos
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.listeningPorts = ports
                self.openSockets = sockets
                self.dockerSnapshot = docker
                self.brewSnapshot = brew
                self.favoriteRepos = finalRepos
                self.isRefreshing = false
            }
        }
    }

    func refreshSocketsAndDocker() {
        Task.detached(priority: .utility) {
            let sockPair = DevOpsBroker.shared.enumerateSocketsViaLibproc(resolveGitContext: true)
            let ports = sockPair.listening.isEmpty ? DevOpsBroker.shared.listListeningPorts() : sockPair.listening
            let docker = DockerSocketClient.shared.snapshot()
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.listeningPorts = ports
                self.openSockets = sockPair.connections
                self.dockerSnapshot = docker
            }
        }
    }

    func terminatePort(_ entry: ListeningPortEntry, escalate: Bool, appState: ModivAppState) {
        let isKo = appState.lang == .ko
        Task { @MainActor [weak self] in
            let res = await DevOpsBroker.shared.terminateOwnProcess(pid: entry.pid, escalateToSIGKILL: escalate)
            let ok = (res["ok"] as? Bool) == true
            if ok {
                let sig = res["signal"] as? String ?? "SIGTERM"
                appState.showToast(isKo ? "PID \(entry.pid) (:\(entry.port)) \(sig) 종료 완료" : "Terminated PID \(entry.pid) (:\(entry.port)) via \(sig)")
            } else {
                let err = res["error"] as? String ?? "blocked"
                appState.showToast(isKo ? "종료 차단됨 (\(err))" : "Blocked (\(err))")
            }
            self?.refreshSocketsAndDocker()
        }
    }

    func dockerAction(_ container: DockerContainerInfo, action: String, appState: ModivAppState) {
        let isKo = appState.lang == .ko
        Task.detached(priority: .userInitiated) {
            let res: DockerActionResult
            switch action {
            case "start": res = DockerSocketClient.shared.startContainer(id: container.id)
            case "stop": res = DockerSocketClient.shared.stopContainer(id: container.id)
            default: res = DockerSocketClient.shared.restartContainer(id: container.id)
            }
            let nextSnap = DockerSocketClient.shared.snapshot()
            await MainActor.run { [weak self] in
                self?.dockerSnapshot = nextSnap
                appState.showToast(
                    res.ok
                        ? (isKo ? "\(container.name) \(action) 완료" : "\(container.name) \(action) complete")
                        : (isKo ? "Docker 오류: \(res.message)" : "Docker error: \(res.message)")
                )
            }
        }
    }

    func loadLogs(for container: DockerContainerInfo) {
        activeLogContainer = container
        isLoadingLogs = true
        Task.detached(priority: .userInitiated) {
            let lines = DockerSocketClient.shared.fetchLogs(containerID: container.id, tail: 150)
            await MainActor.run { [weak self] in
                self?.containerLogs = lines
                self?.isLoadingLogs = false
            }
        }
    }

    func controlBrewService(_ service: HomebrewServiceInfo, action: String, appState: ModivAppState) {
        let isKo = appState.lang == .ko
        Task.detached(priority: .userInitiated) {
            let res = DevOpsBroker.shared.controlHomebrewService(name: service.name, action: action)
            let nextBrew = DevOpsBroker.shared.listHomebrewServices()
            await MainActor.run { [weak self] in
                self?.brewSnapshot = nextBrew
                appState.showToast(
                    res.ok
                        ? (isKo ? "\(service.name) \(action) 완료" : "\(service.name) \(action) done")
                        : (isKo ? "실패: \(res.message)" : "Failed: \(res.message)")
                )
            }
        }
    }

    func addWatchedRepo(path: String) {
        let cleaned = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, !watchedRepoPaths.contains(cleaned) else { return }
        watchedRepoPaths.append(cleaned)
        saveWatchedRepos()
        refreshAll()
    }

    func removeWatchedRepo(path: String) {
        watchedRepoPaths.removeAll { $0 == path }
        saveWatchedRepos()
        refreshAll()
    }

    private func loadPreferences(from host: PluginHost) {
        if let raw = try? host.vault.getKV(pluginID: FlagshipCatalog.devportsID, key: "watched_git_repos_json"),
           let data = raw.data(using: .utf8),
           let list = try? JSONDecoder().decode([String].self, from: data) {
            watchedRepoPaths = list
        }
        if let sock = try? host.vault.getKV(pluginID: FlagshipCatalog.devportsID, key: "docker_socket_override") {
            DockerSocketClient.shared.setSocketOverride(sock)
        }
    }

    private func saveWatchedRepos() {
        guard let data = try? JSONEncoder().encode(watchedRepoPaths),
              let str = String(data: data, encoding: .utf8) else { return }
        try? boundHost?.vault.setKV(pluginID: FlagshipCatalog.devportsID, key: "watched_git_repos_json", value: str)
    }
}

// MARK: - Main Hub Studio View

struct DevOpsHubStudioView: View {
    @ObservedObject var store: DevOpsStudioStore
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState
    let availableWidth: CGFloat

    @State private var newRepoPath: String = ""

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            kpiStrip
            tabAndSearchHeader

            ScrollView(.vertical, showsIndicators: false) {
                switch store.selectedTab {
                case .ports:
                    portsAndGitSection
                case .docker:
                    dockerSection
                case .homebrew:
                    homebrewSection
                case .sockets:
                    socketsSection
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { store.ensureActivated(host: host) }
    }

    // MARK: - KPI Strip

    private var kpiStrip: some View {
        let cols = availableWidth < 680
            ? Array(repeating: GridItem(.flexible(minimum: 0), spacing: 10), count: 2)
            : Array(repeating: GridItem(.flexible(minimum: 0), spacing: 10), count: 4)
        let outboundCount = store.openSockets.filter(\.isOutbound).count
        let brewRunning = store.brewSnapshot.services.filter(\.isRunning).count

        return LazyVGrid(columns: cols, spacing: 10) {
            FlagshipKPITile(
                icon: "network",
                tint: FlagshipPalette.primary,
                title: isKo ? "리스닝 포트" : "Listening Ports",
                value: "\(store.listeningPorts.count)",
                subtitle: "libproc native"
            )
            FlagshipKPITile(
                icon: "shippingbox.fill",
                tint: FlagshipPalette.cyan,
                title: store.dockerSnapshot.runtime.displayName(isKo: isKo),
                value: store.dockerSnapshot.isReachable
                    ? "\(store.dockerSnapshot.runningCount)/\(store.dockerSnapshot.containers.count)"
                    : (isKo ? "대기" : "Idle"),
                subtitle: store.dockerSnapshot.isReachable ? "AF_UNIX UDS" : (isKo ? "데몬 미실행" : "No daemon")
            )
            FlagshipKPITile(
                icon: "cup.and.saucer.fill",
                tint: FlagshipPalette.amber,
                title: isKo ? "Homebrew 서비스" : "Brew Services",
                value: "\(brewRunning)/\(store.brewSnapshot.services.count)",
                subtitle: store.brewSnapshot.brewAvailable ? (isKo ? "실행 중" : "Running") : (isKo ? "미설치" : "Not installed")
            )
            FlagshipKPITile(
                icon: "arrow.up.right.circle.fill",
                tint: FlagshipPalette.indigo,
                title: isKo ? "아웃바운드 소켓" : "Outbound Sockets",
                value: "\(outboundCount)",
                subtitle: isKo ? "전체 \(store.openSockets.count)개" : "\(store.openSockets.count) total"
            )
        }
    }

    private var tabAndSearchHeader: some View {
        HStack(spacing: 10) {
            FlagshipTabBar(items: DevOpsStudioTab.allCases, selection: $store.selectedTab) { tab in
                tab.label(isKo: isKo)
            }
            Spacer(minLength: 6)
            Field(hint: isKo ? "포트 · 프로세스 · 컨테이너 검색" : "Filter ports, process, container...", value: $store.searchQuery)
                .frame(maxWidth: 260)
            Tool("arrow.clockwise", isKo ? "새로고침" : "Refresh", side: 30) {
                store.refreshAll()
            }
        }
        .padding(10)
        .elevatedCard(15)
    }

    // MARK: - Tab 1: Local Ports & Git Context

    private var portsAndGitSection: some View {
        let q = store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = store.listeningPorts.filter { entry in
            if store.ownedPortsOnly && !entry.ownedByCurrentUser { return false }
            guard !q.isEmpty else { return true }
            return "\(entry.port)".contains(q)
                || entry.processName.lowercased().contains(q)
                || entry.runtime.lowercased().contains(q)
                || entry.gitRoot.lowercased().contains(q)
                || entry.gitBranch.lowercased().contains(q)
        }

        return VStack(alignment: .leading, spacing: 14) {
            FlagshipSectionCard(
                title: isKo ? "로컬 리스닝 포트 (UID 소유권 가드)" : "Local Listening Ports (UID Guarded)",
                icon: "bolt.horizontal.circle.fill",
                tint: FlagshipPalette.primary,
                headerTrailing: {
                    Button {
                        store.ownedPortsOnly.toggle()
                    } label: {
                        StatusPill(
                            label: isKo ? "내 프로세스만" : "My UID Only",
                            icon: "person.badge.shield.checkmark",
                            tone: store.ownedPortsOnly ? .accent : .neutral
                        )
                    }
                    .buttonStyle(.plain)
                }
            ) {
                if filtered.isEmpty {
                    FlagshipEmptyState(
                        icon: "network.slash",
                        title: isKo ? "표시할 리스닝 포트가 없습니다" : "No listening ports found",
                        subtitle: isKo ? "로컬 개발 서버(Vite, Next, Postgres 등)가 실행되면 자동으로 프로젝트·Git 브랜치와 함께 매핑됩니다." : "Start a local dev server to see ports mapped with runtime and Git branch."
                    )
                } else {
                    VStack(spacing: 7) {
                        ForEach(filtered) { entry in
                            portRow(entry)
                        }
                    }
                }
            }

            // Favorite Git Repositories Mini Dashboard
            FlagshipSectionCard(
                title: isKo ? "즐겨찾기 · 활성 Git 저장소 대시보드" : "Favorite & Active Git Repositories",
                icon: "arrow.triangle.branch",
                tint: FlagshipPalette.indigo,
                headerTrailing: {
                    HStack(spacing: 6) {
                        Field(hint: isKo ? "저장소 경로 추가 (/Users/...)" : "Add repo path...", value: $newRepoPath, icon: "folder.badge.plus")
                            .frame(width: 220)
                            .onSubmit {
                                store.addWatchedRepo(path: newRepoPath)
                                newRepoPath = ""
                            }
                        Tool("plus", isKo ? "추가" : "Add", selected: true, side: 28) {
                            store.addWatchedRepo(path: newRepoPath)
                            newRepoPath = ""
                        }
                    }
                }
            ) {
                if store.favoriteRepos.isEmpty {
                    Text(isKo ? "포트가 열려 있는 프로젝트나 위에서 추가한 로컬 Git 저장소 상태가 표시됩니다." : "Active port projects and watched local Git repositories appear here.")
                        .font(M.Fonts.label)
                        .foregroundStyle(M.sub)
                        .padding(.vertical, 8)
                } else {
                    VStack(spacing: 7) {
                        ForEach(store.favoriteRepos) { repo in
                            HStack(spacing: 10) {
                                Glyph("folder.fill", 14)
                                    .foregroundStyle(FlagshipPalette.indigo)
                                    .frame(width: 28, height: 28)
                                    .background(FlagshipPalette.indigo.opacity(0.14), in: M.shape(8))
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(repo.name)
                                            .font(M.Fonts.title)
                                            .foregroundStyle(M.ink)
                                        StatusPill(label: repo.branch, icon: "arrow.triangle.branch", tone: .accent)
                                        if repo.dirtyCount > 0 {
                                            StatusPill(label: isKo ? "변경 \(repo.dirtyCount)" : "\(repo.dirtyCount) dirty", tone: .warn)
                                        } else {
                                            StatusPill(label: isKo ? "클린" : "Clean", tone: .ok)
                                        }
                                        if repo.ahead > 0 || repo.behind > 0 {
                                            Text(verbatim: "↑\(repo.ahead) ↓\(repo.behind)")
                                                .font(M.Fonts.metric)
                                                .foregroundStyle(M.sub)
                                        }
                                    }
                                    if !repo.lastCommitShort.isEmpty {
                                        Text(verbatim: "\(repo.lastCommitShort) · \(repo.lastCommitSubject)")
                                            .font(M.Fonts.caption.monospacedDigit())
                                            .foregroundStyle(M.sub)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                                Tool("folder", isKo ? "Finder에서 열기" : "Reveal in Finder", side: 26) {
                                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: repo.path)])
                                }
                                if store.watchedRepoPaths.contains(repo.path) {
                                    Tool("xmark", isKo ? "목록에서 제거" : "Remove", side: 26) {
                                        store.removeWatchedRepo(path: repo.path)
                                    }
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(M.over, in: M.shape(11))
                        }
                    }
                }
            }
        }
        .padding(.bottom, 16)
    }

    private func portRow(_ entry: ListeningPortEntry) -> some View {
        HStack(spacing: 10) {
            Text(verbatim: ":\(entry.port)")
                .font(.system(size: 14, weight: .bold, design: .monospaced).monospacedDigit())
                .foregroundStyle(M.selectedInk)
                .padding(.horizontal, 10)
                .frame(minWidth: 68, minHeight: 30)
                .background(M.selectedRow, in: M.shape(9))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: entry.processName)
                        .font(M.Fonts.title)
                        .foregroundStyle(M.ink)
                        .lineLimit(1)
                    if !entry.runtime.isEmpty {
                        StatusPill(label: entry.runtime, tone: .ok)
                    }
                    Text(verbatim: "PID \(entry.pid)")
                        .font(M.Fonts.metric)
                        .foregroundStyle(M.quiet)
                    if entry.memoryBytes > 0 {
                        Text(verbatim: M.formatBytes(Int64(entry.memoryBytes)))
                            .font(M.Fonts.metric)
                            .foregroundStyle(M.sub)
                    }
                }

                HStack(spacing: 8) {
                    Text(verbatim: "\(entry.address):\(entry.port)")
                        .font(M.Fonts.mono(10.5))
                        .foregroundStyle(M.sub)
                    if !entry.gitRoot.isEmpty {
                        HStack(spacing: 4) {
                            Glyph("arrow.triangle.branch", 10).foregroundStyle(FlagshipPalette.indigo)
                            Text(verbatim: "\(entry.gitRoot) (\(entry.gitBranch.isEmpty ? "git" : entry.gitBranch))")
                                .font(M.Fonts.caption)
                                .foregroundStyle(M.ink)
                            if entry.gitDirtyCount > 0 {
                                Text(verbatim: "*\(entry.gitDirtyCount)")
                                    .font(M.Fonts.mono(10))
                                    .foregroundStyle(M.warn)
                            }
                        }
                    } else if !entry.cwd.isEmpty {
                        Text(URL(fileURLWithPath: entry.cwd).lastPathComponent)
                            .font(M.Fonts.caption)
                            .foregroundStyle(M.quiet)
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 6)

            Tool("safari", "http://localhost:\(entry.port)", side: 28) {
                if let url = URL(string: "http://localhost:\(entry.port)") {
                    NSWorkspace.shared.open(url)
                }
            }

            Tool("doc.on.doc", isKo ? "주소 복사" : "Copy URL", side: 28) {
                ClipboardProBroker.shared.copyPlainString("http://localhost:\(entry.port)")
                appState.showToast("http://localhost:\(entry.port)")
            }

            if !entry.cwd.isEmpty {
                Tool("folder", isKo ? "프로젝트 폴더 열기" : "Reveal CWD", side: 28) {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: entry.cwd)])
                }
            }

            if entry.ownedByCurrentUser {
                Action("stop.fill", isKo ? "종료" : "Stop", kind: .destructive) {
                    store.terminatePort(entry, escalate: true, appState: appState)
                }
            } else {
                StatusPill(label: isKo ? "시스템" : "System", icon: "lock.fill", tone: .neutral)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(M.over, in: M.shape(11))
    }

    // MARK: - Tab 2: Docker / OrbStack Containers & Logs

    private var dockerSection: some View {
        let snap = store.dockerSnapshot
        let q = store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return VStack(alignment: .leading, spacing: 12) {
            if !snap.isReachable {
                FlagshipEmptyState(
                    icon: "shippingbox",
                    title: isKo ? "Docker / OrbStack 데몬 대기 중" : "Docker / OrbStack Standby",
                    subtitle: isKo
                        ? "/var/run/docker.sock 및 ~/.orbstack/run/docker.sock 소켓이 감지되지 않았습니다. OrbStack 또는 Docker Desktop 실행 후 새로고침하세요."
                        : "Neither /var/run/docker.sock nor ~/.orbstack/run/docker.sock is active. Launch OrbStack or Docker Desktop and refresh.",
                    actionTitle: isKo ? "소켓 다시 감지" : "Retry Socket Detection",
                    actionIcon: "arrow.clockwise"
                ) {
                    store.refreshAll()
                }
            } else {
                HStack(spacing: 8) {
                    StatusPill(label: snap.runtime.displayName(isKo: isKo), icon: "shippingbox.fill", tone: .ok)
                    if let path = snap.socketPath {
                        Text(path)
                            .font(M.Fonts.mono(10.5))
                            .foregroundStyle(M.sub)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .elevatedCard(12)

                ForEach(snap.groups) { group in
                    let members = group.containers.filter { c in
                        q.isEmpty || c.name.lowercased().contains(q) || c.image.lowercased().contains(q)
                    }
                    if !members.isEmpty {
                        FlagshipSectionCard(
                            title: group.isStandalone ? (isKo ? "단독 컨테이너" : "Standalone Containers") : "Compose · \(group.projectName)",
                            icon: group.isStandalone ? "cube" : "square.stack.3d.up.fill",
                            tint: FlagshipPalette.cyan,
                            headerTrailing: {
                                StatusPill(label: "\(group.runningCount)/\(group.containers.count)", tone: group.runningCount > 0 ? .ok : .neutral)
                            }
                        ) {
                            VStack(spacing: 7) {
                                ForEach(members) { c in
                                    containerRow(c)
                                }
                            }
                        }
                    }
                }

                if let logTarget = store.activeLogContainer {
                    dockerLogPanel(for: logTarget)
                }
            }
        }
        .padding(.bottom, 16)
    }

    private func containerRow(_ c: DockerContainerInfo) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(c.isRunning ? M.ok : M.quiet)
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(c.name)
                        .font(M.Fonts.title)
                        .foregroundStyle(M.ink)
                    Text(c.shortID)
                        .font(M.Fonts.mono(10))
                        .foregroundStyle(M.quiet)
                    StatusPill(label: c.state, tone: c.isRunning ? .ok : .neutral)
                }
                Text("\(c.image) · \(c.status)")
                    .font(M.Fonts.caption.monospacedDigit())
                    .foregroundStyle(M.sub)
                    .lineLimit(1)

                if !c.ports.isEmpty {
                    FlowChipLayout(spacing: 4, rowSpacing: 4) {
                        ForEach(c.ports.prefix(4)) { p in
                            Button {
                                if let pub = p.publicPort, let url = URL(string: "http://localhost:\(pub)") {
                                    NSWorkspace.shared.open(url)
                                }
                            } label: {
                                Text(p.label)
                                    .font(M.Fonts.mono(10))
                                    .foregroundStyle(p.publicPort != nil ? M.accent : M.sub)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(M.card, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            Spacer(minLength: 6)

            if c.isRunning {
                Action("stop.fill", isKo ? "중지" : "Stop", kind: .destructive) {
                    store.dockerAction(c, action: "stop", appState: appState)
                }
                Tool("arrow.clockwise", isKo ? "재시작" : "Restart", side: 28) {
                    store.dockerAction(c, action: "restart", appState: appState)
                }
            } else {
                Action("play.fill", isKo ? "시작" : "Start", kind: .selected) {
                    store.dockerAction(c, action: "start", appState: appState)
                }
            }

            Tool("doc.text.magnifyingglass", isKo ? "로그 보기" : "View Logs", selected: store.activeLogContainer?.id == c.id, side: 28) {
                store.loadLogs(for: c)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(M.over, in: M.shape(11))
    }

    private func dockerLogPanel(for container: DockerContainerInfo) -> some View {
        FlagshipSectionCard(
            title: isKo ? "컨테이너 로그 · \(container.name)" : "Container Logs · \(container.name)",
            icon: "terminal.fill",
            tint: FlagshipPalette.primary,
            headerTrailing: {
                HStack(spacing: 6) {
                    Tool("arrow.clockwise", isKo ? "새로고침" : "Refresh", side: 24) {
                        store.loadLogs(for: container)
                    }
                    Tool("doc.on.doc", isKo ? "로그 복사" : "Copy Logs", side: 24) {
                        ClipboardProBroker.shared.copyPlainString(store.containerLogs.joined(separator: "\n"))
                        appState.showToast(isKo ? "로그 복사 완료" : "Logs copied")
                    }
                    Tool("xmark", isKo ? "닫기" : "Close", side: 24) {
                        store.activeLogContainer = nil
                        store.containerLogs = []
                    }
                }
            }
        ) {
            if store.isLoadingLogs {
                Text(isKo ? "로그 불러오는 중..." : "Loading logs...")
                    .font(M.Fonts.mono(11))
                    .foregroundStyle(M.sub)
            } else if store.containerLogs.isEmpty {
                Text(isKo ? "출력된 로그가 없습니다." : "No log output.")
                    .font(M.Fonts.mono(11))
                    .foregroundStyle(M.quiet)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(store.containerLogs.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(M.Fonts.mono(10.5))
                                .foregroundStyle(M.ink)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(10)
                }
                .frame(height: 220)
                .background(M.over, in: M.shape(11))
            }
        }
    }

    // MARK: - Tab 3: Homebrew Services

    private var homebrewSection: some View {
        let snap = store.brewSnapshot
        let q = store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = snap.services.filter { q.isEmpty || $0.name.lowercased().contains(q) }

        return Group {
            if !snap.brewAvailable {
                FlagshipEmptyState(
                    icon: "cup.and.saucer",
                    title: isKo ? "Homebrew가 감지되지 않았습니다" : "Homebrew Not Detected",
                    subtitle: isKo ? "/opt/homebrew/bin/brew 또는 /usr/local/bin/brew 경로에 설치되면 로컬 DB 및 백그라운드 서비스를 제어할 수 있습니다." : "Install Homebrew to inspect and control local services."
                )
            } else if filtered.isEmpty {
                FlagshipEmptyState(
                    icon: "cup.and.saucer",
                    title: isKo ? "등록된 Homebrew 서비스가 없습니다" : "No Homebrew Services Registered",
                    subtitle: isKo ? "brew install postgresql / redis 등으로 서비스를 설치하면 여기에서 1클릭 제어할 수 있습니다." : "Installed brew services will appear here for one-click control."
                )
            } else {
                FlagshipSectionCard(
                    title: isKo ? "Homebrew 로컬 서비스" : "Homebrew Local Services",
                    icon: "cup.and.saucer.fill",
                    tint: FlagshipPalette.amber
                ) {
                    VStack(spacing: 7) {
                        ForEach(filtered) { svc in
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(svc.isRunning ? M.ok : (svc.status == "error" ? M.danger : M.quiet))
                                    .frame(width: 8, height: 8)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(svc.name)
                                            .font(M.Fonts.title)
                                            .foregroundStyle(M.ink)
                                        StatusPill(
                                            label: svc.status,
                                            tone: svc.isRunning ? .ok : (svc.status == "error" ? .danger : .neutral)
                                        )
                                    }
                                    if !svc.file.isEmpty {
                                        Text(svc.file)
                                            .font(M.Fonts.caption)
                                            .foregroundStyle(M.sub)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                }
                                Spacer()
                                if svc.isRunning {
                                    Action("stop.fill", isKo ? "중지" : "Stop", kind: .destructive) {
                                        store.controlBrewService(svc, action: "stop", appState: appState)
                                    }
                                    Tool("arrow.clockwise", isKo ? "재시작" : "Restart", side: 28) {
                                        store.controlBrewService(svc, action: "restart", appState: appState)
                                    }
                                } else {
                                    Action("play.fill", isKo ? "시작" : "Start", kind: .selected) {
                                        store.controlBrewService(svc, action: "start", appState: appState)
                                    }
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(M.over, in: M.shape(11))
                        }
                    }
                }
            }
        }
        .padding(.bottom, 16)
    }

    // MARK: - Tab 4: Open Sockets & Outbound Inspector (Sloth + LuLu Style)

    private var socketsSection: some View {
        let q = store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = store.openSockets.filter { conn in
            if store.outboundSocketsOnly && !conn.isOutbound { return false }
            guard !q.isEmpty else { return true }
            return conn.processName.lowercased().contains(q)
                || conn.remoteAddress.lowercased().contains(q)
                || "\(conn.remotePort)".contains(q)
                || "\(conn.localPort)".contains(q)
                || conn.state.lowercased().contains(q)
        }

        return FlagshipSectionCard(
            title: isKo ? "프로세스별 열린 소켓 · 아웃바운드 인스펙터" : "Process Sockets & Outbound Inspector",
            icon: "shield.lefthalf.filled.badge.checkmark",
            tint: FlagshipPalette.indigo,
            headerTrailing: {
                Button {
                    store.outboundSocketsOnly.toggle()
                } label: {
                    StatusPill(
                        label: isKo ? "아웃바운드만 보기" : "Outbound Only",
                        icon: "arrow.up.right",
                        tone: store.outboundSocketsOnly ? .accent : .neutral
                    )
                }
                .buttonStyle(.plain)
            }
        ) {
            if filtered.isEmpty {
                Text(isKo ? "조건에 맞는 활성 소켓이 없습니다." : "No matching open sockets.")
                    .font(M.Fonts.label)
                    .foregroundStyle(M.sub)
                    .padding(.vertical, 12)
            } else {
                LazyVStack(spacing: 6) {
                    ForEach(filtered.prefix(120)) { conn in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 6) {
                                    Text(verbatim: conn.processName)
                                        .font(M.Fonts.label)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(M.ink)
                                    Text(verbatim: "PID \(conn.pid)")
                                        .font(M.Fonts.mono(10))
                                        .foregroundStyle(M.quiet)
                                }
                                Text(verbatim: "\(conn.localEndpoint) -> \(conn.remoteEndpoint)")
                                    .font(M.Fonts.mono(10.5))
                                    .foregroundStyle(M.sub)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer(minLength: 6)
                            StatusPill(
                                label: "\(conn.protocolType) · \(conn.state)",
                                tone: conn.isOutbound ? .accent : .ok
                            )
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(M.over, in: M.shape(10))
                    }
                }
            }
        }
        .padding(.bottom, 16)
    }
}

// MARK: - Popover Compact View (376x590)

struct DevOpsPopoverCompactView: View {
    @ObservedObject var store: DevOpsStudioStore
    @ObservedObject var host: PluginHost
    @ObservedObject var appState: ModivAppState

    @State private var showDocker = false

    private var isKo: Bool { appState.lang == .ko }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ModivSegmentedControl(items: [false, true], selection: $showDocker) { isDk in
                    isDk ? "Docker (\(store.dockerSnapshot.runningCount))" : (isKo ? "포트 (\(store.listeningPorts.count))" : "Ports (\(store.listeningPorts.count))")
                }
                Spacer()
                Tool("arrow.clockwise", isKo ? "새로고침" : "Refresh", side: 26) {
                    store.refreshSocketsAndDocker()
                }
            }

            ScrollView(.vertical, showsIndicators: false) {
                if !showDocker {
                    if store.listeningPorts.isEmpty {
                        Text(isKo ? "활성 로컬 포트 없음" : "No active local ports")
                            .font(M.Fonts.label)
                            .foregroundStyle(M.sub)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 30)
                    } else {
                        LazyVStack(spacing: 5) {
                            ForEach(store.listeningPorts.prefix(16)) { entry in
                                HStack(spacing: 8) {
                                    Text(verbatim: ":\(entry.port)")
                                        .font(M.Fonts.mono(12))
                                        .fontWeight(.bold)
                                        .foregroundStyle(M.selectedInk)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(M.selectedRow, in: M.shape(6))
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(verbatim: entry.gitRoot.isEmpty ? entry.processName : entry.gitRoot)
                                            .font(M.Fonts.label)
                                            .fontWeight(.semibold)
                                            .foregroundStyle(M.ink)
                                            .lineLimit(1)
                                        Text(verbatim: "\(entry.runtime.isEmpty ? entry.processName : entry.runtime) · PID \(entry.pid)")
                                            .font(M.Fonts.caption.monospacedDigit())
                                            .foregroundStyle(M.quiet)
                                    }
                                    Spacer()
                                    Tool("safari", "Open", side: 24) {
                                        if let url = URL(string: "http://localhost:\(entry.port)") {
                                            NSWorkspace.shared.open(url)
                                        }
                                    }
                                    if entry.ownedByCurrentUser {
                                        Tool("stop.fill", isKo ? "종료" : "Stop", side: 24) {
                                            store.terminatePort(entry, escalate: true, appState: appState)
                                        }
                                    }
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(M.over, in: M.shape(9))
                            }
                        }
                    }
                } else {
                    if !store.dockerSnapshot.isReachable {
                        Text(isKo ? "Docker / OrbStack 데몬 미실행" : "Docker / OrbStack Offline")
                            .font(M.Fonts.label)
                            .foregroundStyle(M.sub)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 30)
                    } else {
                        LazyVStack(spacing: 5) {
                            ForEach(store.dockerSnapshot.containers.prefix(16)) { c in
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(c.isRunning ? M.ok : M.quiet)
                                        .frame(width: 7, height: 7)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(c.name)
                                            .font(M.Fonts.label)
                                            .fontWeight(.semibold)
                                            .foregroundStyle(M.ink)
                                            .lineLimit(1)
                                        Text(c.image)
                                            .font(M.Fonts.caption)
                                            .foregroundStyle(M.quiet)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Tool(c.isRunning ? "stop.fill" : "play.fill", c.isRunning ? "Stop" : "Start", side: 24) {
                                        store.dockerAction(c, action: c.isRunning ? "stop" : "start", appState: appState)
                                    }
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(M.over, in: M.shape(9))
                            }
                        }
                    }
                }
            }

            HStack {
                StatusPill(label: "libproc + UDS", tone: .ok)
                Spacer()
                Text(isKo ? "UID 안전 종료" : "UID Guarded")
                    .font(M.Fonts.caption)
                    .foregroundStyle(M.quiet)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(M.cell, in: M.shape(14))
        .onAppear { store.ensureActivated(host: host) }
    }
}
