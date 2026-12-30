import Foundation
import XCTest
@testable import ModivCore

final class LocalizationTests: XCTestCase {
    func testAllTenLanguagesHaveFullKeyParityAndNonEmptyValues() {
        let baseKeys = Set(L10n.enTable.keys)
        XCTAssertGreaterThan(baseKeys.count, 100)

        for lang in ResolvedLanguage.allCases {
            let table = L10n.table(for: lang)
            let missing = baseKeys.subtracting(table.keys)
            XCTAssertTrue(missing.isEmpty, "Language \(lang.rawValue) is missing keys: \(missing.sorted())")
            for key in baseKeys {
                let value = L10n.t(key, lang: lang)
                XCTAssertFalse(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty value for \(lang.rawValue).\(key)")
            }
            XCTAssertFalse(lang.shortLabel.isEmpty)
            XCTAssertFalse(lang.nativeName.isEmpty)
        }
    }

    func testAll26FlagshipModulesHaveMetadataAndTaglinesInAll10Languages() {
        XCTAssertEqual(FlagshipCatalog.all.count, 26)
        for lang in ResolvedLanguage.allCases {
            for manifest in FlagshipCatalog.all {
                let meta = L10n.localizedModuleMeta(id: manifest.id, lang: lang, fallback: manifest)
                XCTAssertFalse(meta.name.isEmpty, "Missing module name for \(manifest.id) in \(lang.rawValue)")
                XCTAssertFalse(meta.subtitle.isEmpty, "Missing module subtitle for \(manifest.id) in \(lang.rawValue)")
                XCTAssertFalse(meta.category.isEmpty, "Missing module category for \(manifest.id) in \(lang.rawValue)")

                let tagline = L10n.localizedModuleTagline(id: manifest.id, lang: lang, fallback: "")
                XCTAssertFalse(tagline.isEmpty, "Missing store tagline for \(manifest.id) in \(lang.rawValue)")
            }
        }
    }

    func testSystemLocaleResolutionAcrossAllSupportedRegions() {
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["ko-KR"]), .ko)
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["en-US"]), .en)
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["ja-JP"]), .ja)
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["zh-Hans-CN"]), .zhHans)
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["zh-SG"]), .zhHans)
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["zh-Hant-TW"]), .zhHant)
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["zh-HK"]), .zhHant)
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["es-MX"]), .es)
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["de-DE"]), .de)
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["fr-CA"]), .fr)
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["pt-BR"]), .ptBR)
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["pt-PT"]), .ptBR)
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["it-IT"]), .it)
        XCTAssertEqual(AppLanguage.it.resolved(), .it)
        XCTAssertEqual(AppLanguage.ptBR.resolved(), .ptBR)
        XCTAssertEqual(AppLanguage.selectableExplicit.count, 10)
        XCTAssertEqual(ResolvedLanguage.allCases.count, 10)
        // Unsupported language gracefully falls back to English
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["nl-NL"]), .en)
        // Secondary preferred language picked if first is unsupported
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["nl-NL", "ja-JP"]), .ja)
    }

    func testItalianTranslationsCoverPrimaryInterfaceAndDashboard() {
        XCTAssertEqual(L10n.t("tab.home", lang: .it), "Inizio")
        XCTAssertEqual(L10n.t("settings.language_sub", lang: .it), "Passa subito tra 10 lingue")
        XCTAssertEqual(L10n.localizedModuleMeta(id: FlagshipCatalog.mxMouseID, lang: .it).category, "Hardware")
        XCTAssertEqual(DashboardWidgetKind.macPulse.title(lang: .it), "Attività del Mac")
        XCTAssertEqual(BentoLayoutPreset.balanced.title(lang: .it), "Bilanciato")
    }

    func testBentoWidgetsAndPresetsLocalizedInAll10Languages() {
        for lang in ResolvedLanguage.allCases {
            for kind in DashboardWidgetKind.allCases {
                XCTAssertFalse(kind.title(lang: lang).isEmpty)
            }
            for preset in BentoLayoutPreset.allCases {
                XCTAssertFalse(preset.title(lang: lang).isEmpty)
            }
        }
    }
}
