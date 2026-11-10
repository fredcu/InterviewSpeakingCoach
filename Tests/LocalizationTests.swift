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

    func testOnDeviceStringsHaveEnglishText() {
        UserDefaults.standard.set("en", forKey: "appLanguage")
        XCTAssertEqual(L("本机"), "On device")
        XCTAssertEqual(L("本机模型"), "On-device models")
        XCTAssertEqual(L("已下载"), "Downloaded")
        XCTAssertEqual(L("可下载"), "Available")
        XCTAssertEqual(L("下载"), "Download")
        XCTAssertEqual(L("存储不足"), "Not enough storage")
        XCTAssertEqual(L("使用蜂窝网络下载？"), "Download over cellular?")
        XCTAssertEqual(L("端侧生成被中断：应用进入后台"),
                       "On-device generation was interrupted: the app went to the background")

        UserDefaults.standard.set("zh-Hans", forKey: "appLanguage")
        XCTAssertEqual(L("本机"), "本机")
        XCTAssertEqual(L("存储不足"), "存储不足")
    }

    func testImportAndQuestionBankStringsHaveEnglishText() {
        UserDefaults.standard.set("en", forKey: "appLanguage")
        XCTAssertEqual(L("从文件导入"), "Import from file")
        XCTAssertEqual(L("替换现有内容？"), "Replace existing text?")
        XCTAssertEqual(L("替换"), "Replace")
        XCTAssertEqual(L("生成示范回答"), "Generate sample answer")
        XCTAssertEqual(L("存入题库"), "Save to question bank")
        XCTAssertEqual(L("已存入题库"), "Saved to question bank")
        XCTAssertEqual(L("没有找到以 ## 或 ### 开头的问题。"), "No questions starting with ## or ### were found.")

        UserDefaults.standard.set("zh-Hans", forKey: "appLanguage")
        XCTAssertEqual(L("从文件导入"), "从文件导入")
        XCTAssertEqual(L("存入题库"), "存入题库")
    }

    func testUnusedQuestionBankStringWasRemoved() throws {
        let source = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Localizable.xcstrings")
        let data = try Data(contentsOf: source)
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: Any])
        XCTAssertNil(strings["文件中没有以 ## 开头的问题。"])
    }

    func testJobStringsHaveEnglishText() {
        UserDefaults.standard.set("en", forKey: "appLanguage")
        XCTAssertEqual(L("当前岗位"), "Current job")
        XCTAssertEqual(L("新增岗位"), "New job")
        XCTAssertEqual(L("新岗位"), "New job")
        XCTAssertEqual(L("删除此岗位"), "Delete this job")
        XCTAssertEqual(L("删除「%@」？"), "Delete \"%@\"?")
        XCTAssertEqual(L("本岗位题目"), "Questions for this job")
        XCTAssertEqual(L("通用题目"), "General questions")
        XCTAssertEqual(L("本岗位"), "This job")
        XCTAssertEqual(L("通用"), "General")

        UserDefaults.standard.set("zh-Hans", forKey: "appLanguage")
        XCTAssertEqual(L("当前岗位"), "当前岗位")
        XCTAssertEqual(L("通用题目"), "通用题目")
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
