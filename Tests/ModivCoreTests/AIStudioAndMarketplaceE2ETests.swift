import XCTest
@testable import ModivBrokers
@testable import ModivCore

final class AIStudioAndMarketplaceE2ETests: XCTestCase {
    private var tempRoot: URL!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("modiv-ai-mkt-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempRoot)
    }

    @MainActor
    func testDetectProvidersRefineAndRemoteSettingsPersistence() async throws {
        let host = try PluginHost(vaultRootURL: tempRoot, keychain: InMemoryKeychainVault())

        // Provider detection always includes auto and instantBuilder
        let providers = host.aiGenerator.detectAvailableProviders(keychain: host.keychain)
        XCTAssertTrue(providers.contains(.auto))
        XCTAssertTrue(providers.contains(.instantBuilder))

        // Keychain AI API key save & load
        try host.saveAIAPIKey("test-key-value", providerKey: "gemini_api_key")
        XCTAssertEqual(host.loadAIAPIKey(providerKey: "gemini_api_key"), "test-key-value")

        // Remote registry URL persistence
        host.saveRemoteRegistryURL("https://modiv.ezbuilder.app")
        XCTAssertEqual(host.loadRemoteRegistryURL(), "https://modiv.ezbuilder.app")

        // Generate -> Refine (preserves plugin ID) -> Publish -> Install -> 0-Byte Purge
        let draft = try await host.aiGenerator.generatePlugin(prompt: "정규식 실시간 매칭 테스터 만들어줘", provider: .instantBuilder)
        let refined = try await host.aiGenerator.refinePlugin(existing: draft.package, instruction: "한글 설명 보강", provider: .instantBuilder)
        XCTAssertEqual(refined.package.id, draft.package.id)

        let (entry, audit) = try host.publishToMarketplace(refined.package)
        XCTAssertTrue(audit.passed)
        let installed = try host.installFromMarketplace(pluginID: entry.id)
        XCTAssertEqual(installed.state, .active)

        let report = try host.purgePlugin(pluginID: entry.id)
        XCTAssertTrue(report.isZeroResidueVerified)
        XCTAssertEqual(report.totalRemainingBytes, 0)
    }

    /// 1) 실제 macOS 커널 `pmset -g assertions`에 잠자기 방지 어서션이 등록·해제되는지 실측 검증
    /// 2) AI 스튜디오 3경로(AI 프롬프트 · 노코드 · 커스텀 JS 코드)로 실사용 미니 앱 제작 -> 7단계 보안 게이트 -> 악성코드 차단 -> 배포 -> .modivpkg 내보내기/임포트 -> 런타임 액션 실행 -> 0-Byte 완전 삭제 검증
    @MainActor
    func testLiveKernelKeepAwakeAssertionAndAIStudioRealAppLifecycle() async throws {
        // --- PART 1: 실제 macOS 커널 IOPMAssertion (pmset -g assertions) 실측 ---
        func readPMSetAssertions() -> String {
            let p = Process()
            let pipe = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
            p.arguments = ["-g", "assertions"]
            p.standardOutput = pipe
            p.standardError = FileHandle.nullDevice
            try? p.run()
            p.waitUntilExit()
            return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        }

        let power = PowerBroker()
        let enabledOK = power.setKeepAwake(enabled: true, durationMinutes: 0, allowDisplaySleep: false)
        XCTAssertTrue(enabledOK, "IOPMAssertionCreateWithName 활성화 실패")
        let activeAssertions = readPMSetAssertions()
        XCTAssertTrue(
            activeAssertions.contains("Modiv"),
            "커널 pmset -g assertions에 Modiv 잠자기 방지 어서션이 등록되지 않음"
        )
        XCTAssertTrue(
            activeAssertions.contains("PreventUserIdleDisplaySleep") || activeAssertions.contains("NoDisplaySleepAssertion"),
            "디스플레이 슬립 방지 어서션 미감지"
        )

        power.setKeepAwake(enabled: false)
        let afterDisable = readPMSetAssertions()
        XCTAssertFalse(
            afterDisable.contains("Modiv Keep Awake"),
            "잠자기 방지 해제 후 커널 어서션이 잔존함"
        )

        // --- PART 2: AI 스튜디오 실전 앱 개발 풀 사이클 (커스텀 실사용 단위 변환 앱) ---
        let host = try PluginHost(vaultRootURL: tempRoot, keychain: InMemoryKeychainVault())

        // 2-1. 커스텀 JS 실사용 미니 앱 (km <-> mile & px <-> rem 변환 + 클립보드 복사)
        let realAppJS = """
        function initialState() {
            return { km: 10, lastCopied: "" };
        }
        function handleAction(state, actionId, payload) {
            var next = Object.assign({}, state);
            if (actionId === "add_5") { next.km = (next.km || 0) + 5; }
            if (actionId === "reset") { next.km = 10; }
            if (actionId === "copy_mile") {
                var miles = ((next.km || 0) * 0.621371).toFixed(2) + " mi";
                next.lastCopied = miles;
                return { state: next, effects: [{ kind: "copy_clipboard", text: miles }] };
            }
            return { state: next, effects: [] };
        }
        function render(state, surface) {
            var km = state.km || 0;
            var miles = (km * 0.621371).toFixed(2);
            return {
                version: 1,
                surface: surface || "command_bar",
                root: {
                    id: "root",
                    type: "stack",
                    axis: "vertical",
                    spacing: 10,
                    children: [
                        { id: "title", type: "text", content: km + " km = " + miles + " mi" },
                        { id: "btn_add", type: "button", title: "+5 km", action_id: "add_5" },
                        { id: "btn_copy", type: "button", title: "Copy", action_id: "copy_mile" }
                    ]
                }
            };
        }
        """
        var spec = NoCodeModuleSpec()
        spec.name = "실시간 단위 변환기"
        spec.subtitle = "km ↔ mile 즉시 변환 및 클립보드 복사"
        spec.iconSymbol = "ruler"
        spec.allowClipboard = true
        let manifest = NoCodeModuleCompiler.compile(spec: spec).manifest
        let sha = MarketplaceClient.sha256Hex(of: Data(realAppJS.utf8))
        let realPkg = ModivPackage(manifest: manifest, scriptSource: realAppJS, sha256Hex: sha)

        // 2-2. 7단계 필수 보안 게이트 통과 검증
        let gateReport = host.runSecurityGate(for: realPkg)
        XCTAssertTrue(gateReport.passed, "정상 커스텀 앱이 보안 게이트에서 차단됨: \(gateReport.blockingReasons)")
        XCTAssertEqual(gateReport.checks.count, 7)

        // 2-3. 악성 코드 삽입 시 보안 게이트가 확실히 차단하는지 검증
        let maliciousJS = realAppJS + "\nfunction bad() { return eval('1+1'); }"
        let badPkg = ModivPackage(
            manifest: manifest,
            scriptSource: maliciousJS,
            sha256Hex: MarketplaceClient.sha256Hex(of: Data(maliciousJS.utf8))
        )
        let badReport = host.runSecurityGate(for: badPkg)
        XCTAssertFalse(badReport.passed, "eval() 악성 코드가 보안 게이트를 통과해버림")

        // 2-4. 로컬 마켓 배포 + .modivpkg 파일 내보내기 & 재임포트
        let (pubEntry, pubAudit) = try host.publishToMarketplace(realPkg)
        XCTAssertTrue(pubAudit.passed)
        let pkgFile = tempRoot.appendingPathComponent("unit-converter.modivpkg")
        try host.marketplace.exportModivPkg(realPkg, to: pkgFile)
        XCTAssertTrue(FileManager.default.fileExists(atPath: pkgFile.path))
        let reimported = try host.marketplace.importModivPkg(from: pkgFile)
        XCTAssertEqual(reimported.id, pubEntry.id)

        // 2-5. 설치 -> 실제 초기 렌더 -> +5km 버튼 액션 실행 -> 클립보드 복사 이펙트 검증
        let installed = try host.installPackage(reimported)
        XCTAssertEqual(installed.state, .active)

        let st0 = try host.scriptSandbox.initialState(script: realAppJS, manifest: manifest, lang: .ko)
        let r0 = try host.scriptSandbox.render(script: realAppJS, manifest: manifest, stateJSON: st0, surface: .commandBar, lang: .ko)
        XCTAssertEqual(r0.tree.root.children?.first?.content, "10 km = 6.21 mi")

        let a1 = try host.scriptSandbox.handleAction(
            script: realAppJS,
            manifest: manifest,
            stateJSON: st0,
            actionID: "add_5",
            payload: [:],
            surface: .commandBar,
            lang: .ko
        )
        XCTAssertEqual(a1.tree.root.children?.first?.content, "15 km = 9.32 mi")

        let a2 = try host.scriptSandbox.handleAction(
            script: realAppJS,
            manifest: manifest,
            stateJSON: a1.stateJSON,
            actionID: "copy_mile",
            payload: [:],
            surface: .commandBar,
            lang: .ko
        )
        XCTAssertEqual(a2.effects.first?.kind, "copy_clipboard")
        XCTAssertEqual(a2.effects.first?.text, "9.32 mi")

        // 2-6. 0-Byte 완전 삭제 검증
        let purge = try host.purgePlugin(pluginID: manifest.id)
        XCTAssertTrue(purge.isZeroResidueVerified)
        XCTAssertEqual(purge.totalRemainingBytes, 0)
    }
}
