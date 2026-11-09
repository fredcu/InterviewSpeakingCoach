import XCTest
@testable import InterviewSpeakingCoach

@MainActor
final class LocalizationTests: XCTestCase {
    private var originalLanguage: Any?

    override func setUp() {
        super.setUp()
        originalLanguage = UserDefaults.standard.object(forKey: "appLanguage")
    }

    override func tearDown() {
        if let originalLanguage {
            UserDefaults.standard.set(originalLanguage, forKey: "appLanguage")
        } else {
            UserDefaults.standard.removeObject(forKey: "appLanguage")
        }
        super.tearDown()
    }

    func testSystemPreferenceFollowsChineseAndFallsBackToEnglish() {
        XCTAssertEqual(AppLanguage.resolved(preference: .system, preferredLanguages: ["zh-Hans", "en-AU"]), .zhHans)
        XCTAssertEqual(AppLanguage.resolved(preference: .system, preferredLanguages: ["zh-Hant"]), .zhHans)
        XCTAssertEqual(AppLanguage.resolved(preference: .system, preferredLanguages: ["zh-HK"]), .zhHans)
        XCTAssertEqual(AppLanguage.resolved(preference: .system, preferredLanguages: ["en-AU"]), .en)
        XCTAssertEqual(AppLanguage.resolved(preference: .system, preferredLanguages: ["ja"]), .en)
        XCTAssertEqual(AppLanguage.resolved(preference: .system, preferredLanguages: []), .en)

        XCTAssertEqual(AppLanguage.resolved(preference: .en, preferredLanguages: ["zh-Hans"]), .en)
        XCTAssertEqual(AppLanguage.resolved(preference: .zhHans, preferredLanguages: ["en-AU"]), .zhHans)
    }

    func testStoredLanguageDefaultsToSystemAndPersists() {
        UserDefaults.standard.removeObject(forKey: "appLanguage")
        let suiteName = "L10N1-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { UserDefaults.standard.removeObject(forKey: "appLanguage") }

        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.appLanguage, .system)

        settings.appLanguage = .en
        XCTAssertEqual(defaults.string(forKey: "appLanguage"), "en")
        XCTAssertEqual(AppSettings(defaults: defaults).appLanguage, .en)

        settings.appLanguage = .zhHans
        XCTAssertEqual(AppSettings(defaults: defaults).appLanguage, .zhHans)
    }

    func testLReturnsEnglishAndChineseForTheSameKeys() {
        UserDefaults.standard.set("en", forKey: "appLanguage")
        XCTAssertEqual(L("删除"), "Delete")
        XCTAssertEqual(L("未知错误"), "Unknown error")
        XCTAssertEqual(LLMError.emptyResponse.errorDescription,
                       "The model returned nothing. Load an Instruct (non-thinking) model and try again.")

        UserDefaults.standard.set("zh-Hans", forKey: "appLanguage")
        XCTAssertEqual(L("删除"), "删除")
        XCTAssertEqual(L("未知错误"), "未知错误")
        XCTAssertEqual(LLMError.emptyResponse.errorDescription,
                       "模型返回空内容。请加载 Instruct/非 Thinking 模型后重试。")
    }

    func testEnglishStringsTableCoversTheCatalogWithoutUntranslatedValues() throws {
        let bundle = Bundle.main
        let table = try XCTUnwrap(bundle.url(forResource: "Localizable",
                                             withExtension: "strings",
                                             subdirectory: nil,
                                             localization: "en"),
                                  "en.lproj/Localizable.strings is missing from the app bundle")
        let entries = try XCTUnwrap(NSDictionary(contentsOf: table) as? [String: String])

        XCTAssertGreaterThanOrEqual(entries.count, 200)
        let han = entries.filter { key, value in
            value.isEmpty || value.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
        }
        XCTAssertEqual(han.keys.sorted(), [])
        XCTAssertEqual(entries["删除"], "Delete")
        XCTAssertEqual(entries["%lld 次"], "%lld times")
    }
}
