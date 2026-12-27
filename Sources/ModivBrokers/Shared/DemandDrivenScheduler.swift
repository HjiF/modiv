import Foundation

/// 3계층 전력 인지 폴링 티어.
/// - foreground: 현재 화면에 열린 스튜디오 1개만 부스트(예: 1 Hz).
/// - menuBar: 상단 상태바에 고정된 최대 3개 모듈만 E-코어 타이머 병합(tolerance 0.5s)으로 경량 샘플링.
/// - idle: 이벤트 기반 0-Polling(타이머 미생성).
public enum ScheduleTier: String, Sendable, Equatable, CaseIterable {
    case foreground
    case menuBar
    case idle
}

/// 12종 플래그십의 백그라운드 폴링을 3계층 전력 모델로 통제하는 중앙 스케줄러.
public final class DemandDrivenScheduler: @unchecked Sendable {
    public static let shared = DemandDrivenScheduler()

    private final class Job {
        let id: UUID
        let owner: String
        let tier: ScheduleTier
        let interval: TimeInterval
        let tolerance: TimeInterval
        let action: @Sendable () -> Void
        var timer: DispatchSourceTimer?

        init(
            id: UUID,
            owner: String,
            tier: ScheduleTier,
            interval: TimeInterval,
            tolerance: TimeInterval,
            action: @escaping @Sendable () -> Void
        ) {
            self.id = id
            self.owner = owner
            self.tier = tier
            self.interval = max(0.05, interval)
            self.tolerance = max(0.01, tolerance)
            self.action = action
        }

        func cancelTimer() {
            timer?.setEventHandler {}
            timer?.cancel()
            timer = nil
        }
    }

    private let lock = NSLock()
    private let queue = DispatchQueue(
        label: "app.ezbuilder.modiv.scheduler",
        qos: .utility,
        attributes: .concurrent
    )
    private var jobs: [UUID: Job] = [:]
    private var activeForegroundOwner: String?
    private var menuBarPinnedOwners: Set<String> = []
    private var isGloballySuspended: Bool = false

    public init() {}

    deinit {
        lock.lock()
        for job in jobs.values {
            job.cancelTimer()
        }
        jobs.removeAll()
        lock.unlock()
    }

    /// 주기 작업을 등록한다. 현재 전력 티어 조건을 만족하는 경우에만 즉시 타이머를 시작한다.
    @discardableResult
    public func register(
        owner: String,
        tier: ScheduleTier,
        interval: TimeInterval,
        tolerance: TimeInterval = 0.5,
        action: @escaping @Sendable () -> Void
    ) -> UUID {
        let id = UUID()
        let job = Job(id: id, owner: owner, tier: tier, interval: interval, tolerance: tolerance, action: action)
        lock.lock()
        jobs[id] = job
        reconcileLocked(job)
        lock.unlock()
        return id
    }

    /// 단일 작업 ID 해제.
    public func unregister(id: UUID) {
        lock.lock()
        if let job = jobs.removeValue(forKey: id) {
            job.cancelTimer()
        }
        lock.unlock()
    }

    /// 특정 플래그십 모듈(owner)의 모든 스케줄 작업을 해제한다(일시중지/0-Byte 삭제 시 필수).
    public func unregister(owner: String) {
        lock.lock()
        let keys = jobs.values.filter { $0.owner == owner }.map(\.id)
        for key in keys {
            jobs.removeValue(forKey: key)?.cancelTimer()
        }
        if activeForegroundOwner == owner {
            activeForegroundOwner = nil
        }
        menuBarPinnedOwners.remove(owner)
        lock.unlock()
    }

    /// 현재 포그라운드 스튜디오 오너를 전환한다. 선택된 1개 모듈의 `.foreground` 타이머만 실행하고 나머지는 자동 중지한다.
    public func setActiveForegroundOwner(_ owner: String?) {
        lock.lock()
        guard activeForegroundOwner != owner else {
            lock.unlock()
            return
        }
        activeForegroundOwner = owner
        for job in jobs.values where job.tier == .foreground {
            reconcileLocked(job)
        }
        lock.unlock()
    }

    /// 상태바 고정 모듈 집합을 동기화한다(최대 3개).
    public func setMenuBarPinnedOwners(_ owners: Set<String>) {
        lock.lock()
        let capped = Set(owners.sorted().prefix(3))
        guard menuBarPinnedOwners != capped else {
            lock.unlock()
            return
        }
        menuBarPinnedOwners = capped
        for job in jobs.values where job.tier == .menuBar {
            reconcileLocked(job)
        }
        lock.unlock()
    }

    /// 전체 스케줄러 일시정지(앱 종료·절전 전환 시).
    public func suspendAll() {
        lock.lock()
        isGloballySuspended = true
        for job in jobs.values {
            job.cancelTimer()
        }
        lock.unlock()
    }

    /// 전체 스케줄러 재개.
    public func resumeAll() {
        lock.lock()
        isGloballySuspended = false
        for job in jobs.values {
            reconcileLocked(job)
        }
        lock.unlock()
    }

    public func currentForegroundOwner() -> String? {
        lock.lock()
        defer { lock.unlock() }
        return activeForegroundOwner
    }

    public func activeJobCount() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return jobs.values.filter { $0.timer != nil }.count
    }

    public func totalRegisteredJobCount() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return jobs.count
    }

    public func registeredOwners() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return Array(Set(jobs.values.map(\.owner))).sorted()
    }

    private func shouldRunLocked(_ job: Job) -> Bool {
        guard !isGloballySuspended else { return false }
        switch job.tier {
        case .foreground:
            return activeForegroundOwner == job.owner
        case .menuBar:
            return menuBarPinnedOwners.contains(job.owner)
        case .idle:
            return false
        }
    }

    private func reconcileLocked(_ job: Job) {
        if shouldRunLocked(job) {
            if job.timer == nil {
                let timer = DispatchSource.makeTimerSource(queue: queue)
                let leewayMs = Int(job.tolerance * 1000.0)
                timer.schedule(
                    deadline: .now() + job.interval,
                    repeating: job.interval,
                    leeway: .milliseconds(max(10, leewayMs))
                )
                timer.setEventHandler(handler: job.action)
                job.timer = timer
                timer.resume()
            }
        } else if job.timer != nil {
            job.cancelTimer()
        }
    }
}
