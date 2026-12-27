import CoreGraphics
import ModivBrokers
import ModivCore
import SwiftUI

/// 선택된 디스플레이 상단 원클릭 제어 스트립 (주 디스플레이 지정 · HDR · 음소거 · 대기 · 설정 보호).
struct DisplayQuickActionsBar: View {
    let node: DisplayTopologyNode
    let snapshot: DDCHardwareSnapshot?
    let isMuted: Bool
    let isProbing: Bool
    let isKo: Bool
    let onSetMain: () -> Void
    let onToggleHDR: (Bool) -> Void
    let onToggleMute: (Bool) -> Void
    let onStandby: () -> Void
    let onToggleProtection: (Bool) -> Void
    let onResyncHardware: () -> Void

    var body: some View {
        FlowChipLayout(spacing: 8, rowSpacing: 8) {
            if !node.isMain {
                Action("star.fill", isKo ? "주 디스플레이 지정" : "Set as Main", kind: .primary) {
                    onSetMain()
                }
            } else {
                HStack(spacing: 5) {
                    Glyph("star.fill", 10.5)
                    Text(isKo ? "주 디스플레이" : "Main Display")
                        .font(M.Fonts.small)
                        .lineLimit(1)
                }
                .foregroundStyle(M.accent)
                .padding(.horizontal, 11)
                .frame(height: 28)
                .background(M.accent.opacity(0.14), in: M.shape(9))
            }

            if node.supportsHDR {
                Action(
                    node.isHDREnabled ? "sparkles" : "sun.max",
                    node.isHDREnabled ? (isKo ? "HDR 켜짐" : "HDR On") : (isKo ? "HDR 켜기" : "Enable HDR"),
                    kind: node.isHDREnabled ? .selected : .soft
                ) {
                    onToggleHDR(!node.isHDREnabled)
                }
            }

            if !node.isBuiltIn && node.supportsDDC {
                let muteSupported = snapshot?.audioMuteSupported ?? true
                Action(
                    isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                    isMuted ? (isKo ? "음소거됨" : "Muted") : (isKo ? "스피커 음소거" : "Mute"),
                    kind: isMuted ? .selected : .soft
                ) {
                    onToggleMute(!isMuted)
                }
                .disabled(!muteSupported)
                .opacity(muteSupported ? 1.0 : 0.45)

                Action("moon.zzz.fill", isKo ? "모니터 대기" : "Standby", kind: .soft) {
                    onStandby()
                }
            }

            Action(
                node.isProtected ? "lock.shield.fill" : "lock.shield",
                node.isProtected ? (isKo ? "설정 보호 켜짐" : "Protected") : (isKo ? "설정 보호" : "Protect Settings"),
                kind: node.isProtected ? .selected : .soft
            ) {
                onToggleProtection(!node.isProtected)
            }

            if !node.isBuiltIn && node.supportsDDC {
                Action(
                    "arrow.triangle.2.circlepath",
                    isKo ? "하드웨어 실측 동기화" : "Sync Hardware DDC",
                    kind: .soft
                ) {
                    onResyncHardware()
                }
                .disabled(isProbing)
                .opacity(isProbing ? 0.65 : 1.0)
            }
        }
        .transaction { $0.animation = nil }
    }
}

/// 화면 회전(0/90/180/270°) 및 디스플레이 미러링 제어 섹션.
struct DisplayRotationAndMirrorSection: View {
    let selected: DisplayTopologyNode
    let allNodes: [DisplayTopologyNode]
    let isKo: Bool
    let onRotate: (Int) -> Void
    let onSetMirror: (CGDirectDisplayID?) -> Void

    private let angles = [0, 90, 180, 270]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            FlagshipSectionCard(
                title: isKo ? "화면 회전 · 디스플레이 미러링" : "Rotation & Display Mirroring",
                icon: "rotate.right",
                tint: FlagshipPalette.indigo
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Text(isKo ? "화면 방향" : "Orientation")
                            .font(M.Fonts.label)
                            .foregroundStyle(M.sub)
                        Spacer()
                        HStack(spacing: 6) {
                            ForEach(angles, id: \.self) { angle in
                                let active = selected.rotationDegrees == angle
                                Action(
                                    angle == 0 ? "rectangle" : "rotate.right",
                                    "\(angle)°",
                                    kind: active ? .primary : .soft
                                ) {
                                    onRotate(angle)
                                }
                            }
                        }
                    }

                    let others = allNodes.filter { $0.id != selected.id }
                    if !others.isEmpty {
                        HStack(spacing: 8) {
                            Text(isKo ? "미러링" : "Mirroring")
                                .font(M.Fonts.label)
                                .foregroundStyle(M.sub)
                            Spacer()
                            FlowChipLayout(spacing: 6, rowSpacing: 6) {
                                Action(
                                    "rectangle.split.2x1",
                                    isKo ? "확장 디스플레이" : "Extended",
                                    kind: !selected.isMirrored ? .selected : .soft
                                ) {
                                    onSetMirror(nil)
                                }
                                ForEach(others) { other in
                                    let isMirroringThis = selected.mirrorMasterID == other.id
                                    Action(
                                        "rectangle.on.rectangle",
                                        isKo ? "\(other.name) 미러" : "Mirror \(other.name)",
                                        kind: isMirroringThis ? .primary : .soft
                                    ) {
                                        onSetMirror(other.id)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/// 화질 미세 조정(RGB 게인 · 색온도 · 선명도), ColorSync ICC 프로필, 공장 초기화, raw VCP 콘솔 탭.
struct DisplayColorAndDDCProTab: View {
    let selected: DisplayTopologyNode
    let snapshot: DDCHardwareSnapshot?
    let isKo: Bool

    @Binding var redGain: Double
    @Binding var greenGain: Double
    @Binding var blueGain: Double
    @Binding var sharpnessValue: Double
    @Binding var sharpnessMax: Int
    @Binding var activeColorPreset: UInt16?

    let colorProfiles: [ColorSyncProfileInfo]
    let currentProfileURL: URL?
    let currentProfileName: String

    let onRGBChange: () -> Void
    let onSharpnessChange: (Int) -> Void
    let onSelectColorPreset: (DDCColorPreset) -> Void
    let onSelectColorProfile: (URL?) -> Void
    let onFactoryReset: (DDCFactoryResetKind) -> Void
    let onResetGamma: () -> Void
    let onToast: (String) -> Void

    @State private var confirmFullReset: Bool = false
    @State private var vcpHexInput: String = "10"
    @State private var vcpWriteValue: String = ""
    @State private var vcpLastResult: String = ""
    @State private var vcpBusy: Bool = false

    private let quickVCPCodes: [(hex: String, ko: String, en: String)] = [
        ("10", "밝기 0x10", "Bright 0x10"),
        ("12", "명암 0x12", "Contrast 0x12"),
        ("14", "색온도 0x14", "Temp 0x14"),
        ("60", "입력 0x60", "Input 0x60"),
        ("62", "음량 0x62", "Vol 0x62"),
        ("87", "선명도 0x87", "Sharp 0x87"),
        ("D6", "전원 0xD6", "Power 0xD6")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !selected.isBuiltIn && selected.supportsDDC {
                ddcImageFineTuningCard
            }

            colorSyncProfileCard

            if !selected.isBuiltIn && selected.supportsDDC {
                monitorResetCard
                rawVCPConsoleCard
            }
        }
        .alert(
            isKo ? "\(selected.name) 공장 초기화를 실행할까요?" : "Run Factory Reset on \(selected.name)?",
            isPresented: $confirmFullReset
        ) {
            Button(isKo ? "취소" : "Cancel", role: .cancel) {}
            Button(isKo ? "공장 초기화 실행 (VCP 0x04)" : "Factory Reset (VCP 0x04)", role: .destructive) {
                onFactoryReset(.full)
            }
        } message: {
            Text(
                isKo
                    ? "모니터 하드웨어의 밝기·명암·색상·OSD 설정이 출고 초기값으로 재설정됩니다."
                    : "All monitor hardware brightness, contrast, color, and OSD settings will be restored to factory defaults."
            )
        }
    }

    // MARK: - 1. RGB Gain / Color Temp Preset / Sharpness

    private var ddcImageFineTuningCard: some View {
        FlagshipSectionCard(
            title: isKo ? "DDC 화질 미세조정 (RGB 게인 · 색온도 · 선명도)" : "DDC Image Fine-Tuning (RGB · Color Temp · Sharpness)",
            icon: "slider.horizontal.3",
            tint: FlagshipPalette.primary,
            headerTrailing: {
                Action("arrow.counterclockwise", isKo ? "RGB 100%" : "RGB 100%", kind: .soft) {
                    redGain = 100
                    greenGain = 100
                    blueGain = 100
                    onRGBChange()
                }
            }
        ) {
            FlagshipSliderRow(
                icon: "circle.fill",
                tint: FlagshipPalette.rose,
                title: isKo ? "Red 게인 (VCP 0x16)" : "Red Gain (VCP 0x16)",
                valueLabel: "\(Int(redGain.rounded()))%",
                value: $redGain,
                range: 0...100,
                step: 1
            )
            .onChange(of: redGain) { _, _ in onRGBChange() }

            FlagshipSliderRow(
                icon: "circle.fill",
                tint: FlagshipPalette.cyan,
                title: isKo ? "Green 게인 (VCP 0x18)" : "Green Gain (VCP 0x18)",
                valueLabel: "\(Int(greenGain.rounded()))%",
                value: $greenGain,
                range: 0...100,
                step: 1
            )
            .onChange(of: greenGain) { _, _ in onRGBChange() }

            FlagshipSliderRow(
                icon: "circle.fill",
                tint: FlagshipPalette.primary,
                title: isKo ? "Blue 게인 (VCP 0x1A)" : "Blue Gain (VCP 0x1A)",
                valueLabel: "\(Int(blueGain.rounded()))%",
                value: $blueGain,
                range: 0...100,
                step: 1
            )
            .onChange(of: blueGain) { _, _ in onRGBChange() }

            if sharpnessMax > 0 {
                FlagshipSliderRow(
                    icon: "viewfinder",
                    tint: FlagshipPalette.indigo,
                    title: isKo ? "선명도 (VCP 0x87 · 0~\(sharpnessMax))" : "Sharpness (VCP 0x87 · 0~\(sharpnessMax))",
                    valueLabel: "\(Int(sharpnessValue.rounded()))/\(sharpnessMax)",
                    value: $sharpnessValue,
                    range: 0...Double(max(1, sharpnessMax)),
                    step: 1
                )
                .onChange(of: sharpnessValue) { _, next in
                    onSharpnessChange(Int(next.rounded()))
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(isKo ? "색온도 프리셋 (VCP 0x14)" : "Color Temperature Preset (VCP 0x14)")
                    .font(M.Fonts.caption)
                    .foregroundStyle(M.sub)
                FlowChipLayout(spacing: 6, rowSpacing: 6) {
                    ForEach(DDCColorPreset.allCases) { preset in
                        let isCur = activeColorPreset == preset.rawValue
                        Action("thermometer.medium", preset.label, kind: isCur ? .primary : .soft) {
                            onSelectColorPreset(preset)
                        }
                    }
                }
            }
        }
    }

    // MARK: - 2. ColorSync ICC Color Profiles

    private var colorSyncProfileCard: some View {
        FlagshipSectionCard(
            title: isKo ? "ColorSync ICC 색 프로필" : "ColorSync ICC Color Profiles",
            icon: "paintpalette.fill",
            tint: FlagshipPalette.indigo,
            headerTrailing: {
                StatusPill(label: currentProfileName, tone: .accent)
            }
        ) {
            FlowChipLayout(spacing: 6, rowSpacing: 6) {
                Action("arrow.uturn.backward", isKo ? "공장 기본 프로필" : "Factory Default", kind: currentProfileURL == nil ? .primary : .soft) {
                    onSelectColorProfile(nil)
                }
                ForEach(colorProfiles.prefix(12)) { profile in
                    let active = currentProfileURL?.path == profile.urlPath
                    Action("circle.hexagongrid.fill", profile.name, kind: active ? .primary : .soft) {
                        onSelectColorProfile(profile.url)
                    }
                }
            }
        }
    }

    // MARK: - 3. Factory Reset & Sub-Resets

    private var monitorResetCard: some View {
        FlagshipSectionCard(
            title: isKo ? "모니터 초기화 · 공장 초기화 (VESA MCCS)" : "Monitor Reset & Factory Reset (VESA MCCS)",
            icon: "arrow.counterclockwise.circle.fill",
            tint: FlagshipPalette.amber
        ) {
            FlowChipLayout(spacing: 8, rowSpacing: 8) {
                Action("sun.max", isKo ? "밝기·명암 초기화 (0x05)" : "Reset Brightness/Contrast (0x05)", kind: .soft) {
                    onFactoryReset(.brightnessContrast)
                }
                Action("paintpalette", isKo ? "색상 기본값 복원 (0x08)" : "Reset Color (0x08)", kind: .soft) {
                    onFactoryReset(.color)
                }
                Action("waveform.path", isKo ? "macOS 감마 복원" : "Reset macOS Gamma", kind: .soft) {
                    onResetGamma()
                }
                Action("exclamationmark.triangle.fill", isKo ? "공장 초기화 (0x04)" : "Factory Reset (0x04)", kind: .destructive) {
                    confirmFullReset = true
                }
            }
        }
    }

    // MARK: - 4. Raw DDC/CI VCP Expert Console

    private var rawVCPConsoleCard: some View {
        FlagshipSectionCard(
            title: isKo ? "DDC/CI VCP 직접 조회 · 전송 콘솔" : "Raw DDC/CI VCP Read / Write Console",
            icon: "terminal.fill",
            tint: FlagshipPalette.cyan
        ) {
            FlowChipLayout(spacing: 6, rowSpacing: 6) {
                ForEach(quickVCPCodes, id: \.hex) { item in
                    Action("number", isKo ? item.ko : item.en, kind: vcpHexInput.uppercased() == item.hex ? .selected : .soft) {
                        vcpHexInput = item.hex
                        runVCPRead()
                    }
                }
            }

            HStack(spacing: 8) {
                Field(hint: isKo ? "VCP Hex (예: 10)" : "VCP Hex (e.g. 10)", value: $vcpHexInput, icon: "number")
                    .frame(maxWidth: 160)
                Field(hint: isKo ? "쓰기 값 (정수)" : "Write value (int)", value: $vcpWriteValue, icon: "pencil")
                    .frame(maxWidth: 160)
                Action("magnifyingglass", isKo ? "읽기" : "Read", kind: .selected) {
                    runVCPRead()
                }
                Action("paperplane.fill", isKo ? "쓰기" : "Write", kind: .soft) {
                    runVCPWrite()
                }
                Spacer(minLength: 0)
            }

            if !vcpLastResult.isEmpty {
                HStack(spacing: 8) {
                    Glyph("checkmark.circle.fill", 13)
                        .foregroundStyle(FlagshipPalette.cyan)
                    Text(vcpLastResult)
                        .font(M.Fonts.mono(11.5))
                        .foregroundStyle(M.ink)
                        .textSelection(.enabled)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(M.over, in: M.shape(10))
            }
        }
    }

    private func parseHexCode(_ raw: String) -> UInt8? {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "0x", with: "", options: .caseInsensitive)
        return UInt8(cleaned, radix: 16)
    }

    private func runVCPRead() {
        guard !vcpBusy, let code = parseHexCode(vcpHexInput) else {
            onToast(isKo ? "유효한 16진수 VCP 코드(00~FF)를 입력하십시오." : "Enter a valid hex VCP code (00-FF).")
            return
        }
        vcpBusy = true
        let displayID = selected.id
        let isKorean = isKo
        DispatchQueue.global(qos: .userInitiated).async {
            let res = DisplayBroker.shared.readRawVCP(code: code, for: displayID)
            DispatchQueue.main.async {
                vcpBusy = false
                let hexStr = String(format: "0x%02X", code)
                if let res {
                    vcpWriteValue = "\(res.current)"
                    vcpLastResult = isKorean
                        ? "VCP \(hexStr) → 현재 \(res.current) / 최대 \(res.maximum) (\(res.percentage)% · 0x\(String(format: "%04X", res.current)))"
                        : "VCP \(hexStr) → cur \(res.current) / max \(res.maximum) (\(res.percentage)% · 0x\(String(format: "%04X", res.current)))"
                } else {
                    vcpLastResult = isKorean
                        ? "VCP \(hexStr) → 응답 없음 또는 모니터 미지원 코드"
                        : "VCP \(hexStr) → No response or unsupported by monitor"
                }
            }
        }
    }

    private func runVCPWrite() {
        guard !vcpBusy,
              let code = parseHexCode(vcpHexInput),
              let val = UInt16(vcpWriteValue.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            onToast(isKo ? "유효한 VCP Hex 코드와 정수 값을 입력하십시오." : "Enter a valid VCP hex code and integer value.")
            return
        }
        vcpBusy = true
        let displayID = selected.id
        let isKorean = isKo
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = DisplayBroker.shared.writeRawVCP(code: code, value: val, for: displayID)
            DispatchQueue.main.async {
                vcpBusy = false
                let hexStr = String(format: "0x%02X", code)
                vcpLastResult = ok
                    ? (isKorean ? "VCP \(hexStr) ← \(val) 전송 완료" : "Wrote \(val) to VCP \(hexStr)")
                    : (isKorean ? "VCP \(hexStr) 쓰기 실패" : "Failed writing VCP \(hexStr)")
                onToast(vcpLastResult)
            }
        }
    }
}

/// 외장 모니터 전원 끄기/켜기·절전 복귀 시 밝기(및 선택적 화질) 자동 복원 제어 카드.
struct DisplayAutoRestoreCard: View {
    let selected: DisplayTopologyNode
    let config: DisplayAutoRestoreConfig
    let target: DisplayAutoRestoreTarget?
    let currentSliderBrightness: Int
    let isRestoring: Bool
    let isKo: Bool
    let onToggleDisplayRestore: (Bool) -> Void
    let onToggleWatchdog: (Bool) -> Void
    let onTogglePictureRestore: (Bool) -> Void
    let onSaveCurrentAsTarget: () -> Void
    let onRestoreNow: () -> Void

    private var isTargetEnabled: Bool {
        config.globalEnabled && (target?.enabled ?? false)
    }

    private var lastRestoreText: String? {
        guard let target,
              let epoch = target.lastRestoredAtEpoch,
              let restoredVal = target.lastRestoredValue else { return nil }
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        let timeStr = fmt.string(from: Date(timeIntervalSince1970: epoch))
        if let before = target.lastObservedBeforeRestore {
            return isKo
                ? "최근 복원 \(before)% → \(restoredVal)% (\(timeStr))"
                : "Restored \(before)% → \(restoredVal)% (\(timeStr))"
        }
        return isKo ? "최근 복원 \(restoredVal)% (\(timeStr))" : "Restored \(restoredVal)% (\(timeStr))"
    }

    var body: some View {
        FlagshipSectionCard(
            title: isKo ? "전원 · 절전 복귀 시 밝기 자동 복원" : "Auto-Restore Brightness on Power / Wake",
            icon: "arrow.trianglehead.2.counterclockwise.rotate.90",
            tint: FlagshipPalette.cyan,
            headerTrailing: {
                if let target, isTargetEnabled {
                    StatusPill(
                        label: isKo ? "복원 목표 \(target.targetBrightness)%" : "Target \(target.targetBrightness)%",
                        icon: "checkmark.shield.fill",
                        tone: .ok
                    )
                } else {
                    StatusPill(
                        label: isKo ? "꺼짐" : "Off",
                        tone: .neutral
                    )
                }
            }
        ) {
            FlagshipToggleRow(
                icon: "sun.max.trianglebadge.exclamationmark",
                tint: FlagshipPalette.amber,
                title: isKo ? "\(selected.name) 밝기 자동 기억 · 복원" : "Remember & Restore \(selected.name) Brightness",
                subtitle: isKo
                    ? "모니터 전원을 껐다 켜거나 절전에서 깨어날 때 실측 DDC를 확인해 저장된 밝기로 자동 복원합니다."
                    : "Verifies hardware DDC on wake or power cycle and restores your saved brightness.",
                isOn: Binding(
                    get: { isTargetEnabled },
                    set: { onToggleDisplayRestore($0) }
                )
            ) { _ in }

            if isTargetEnabled {
                FlagshipToggleRow(
                    icon: "bolt.shield.fill",
                    tint: FlagshipPalette.cyan,
                    title: isKo ? "하드웨어 초기화 상시 감시 (전원 버튼 껐다 켤 때 자동 복구)" : "Hardware Reset Watchdog (Power-Button Guard)",
                    subtitle: isKo
                        ? "연결이 끊기지 않고 밝기만 20% 등으로 초기화되는 보조 모니터도 12초 내 자동 감지·복원합니다."
                        : "Detects monitors that reset brightness to 20% without dropping display link (12s interval).",
                    isOn: Binding(
                        get: { config.watchdogEnabled },
                        set: { onToggleWatchdog($0) }
                    )
                ) { _ in }

                FlagshipToggleRow(
                    icon: "paintpalette.fill",
                    tint: FlagshipPalette.indigo,
                    title: isKo ? "명암 · 색온도 · RGB 화질 설정도 함께 복원" : "Also Restore Contrast, Color Temp & RGB Gain",
                    subtitle: isKo
                        ? "밝기 복원 시 저장된 명암(0x12)·색온도(0x14)·RGB 게인도 순서대로 재적용합니다."
                        : "Re-applies saved contrast (0x12), color preset (0x14), and RGB gain after brightness.",
                    isOn: Binding(
                        get: { target?.restorePictureSettings ?? false },
                        set: { onTogglePictureRestore($0) }
                    )
                ) { _ in }
            }

            HStack(spacing: 8) {
                Action("square.and.arrow.down", isKo ? "현재 값(\(currentSliderBrightness)%) 목표 저장" : "Save \(currentSliderBrightness)% as Target", kind: .soft) {
                    onSaveCurrentAsTarget()
                }
                Action(
                    "arrow.clockwise.circle.fill",
                    isRestoring ? (isKo ? "복원 중..." : "Restoring...") : (isKo ? "지금 복원" : "Restore Now"),
                    kind: .primary
                ) {
                    onRestoreNow()
                }
                .disabled(isRestoring || target == nil)
                .opacity((isRestoring || target == nil) ? 0.55 : 1.0)

                Spacer(minLength: 4)

                if let text = lastRestoreText {
                    StatusPill(label: text, tone: .accent)
                }
            }
        }
    }
}
