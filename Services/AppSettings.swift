import Foundation
import Combine
import Security

#if os(iOS)
// Fred's Mac running LM Studio on the home LAN; change in Settings if its IP changes.
private let recommendedServerURL = "http://192.168.1.249:1234/v1"
#else
private let recommendedServerURL = "http://127.0.0.1:1234/v1"
#endif

enum ModelProvider: String, CaseIterable, Identifiable {
    case local
    case openAI
    /// Weights live in the app; no network request is made for any task.
    case onDevice

    var id: String { rawValue }
}

enum AppLanguage: String, CaseIterable, Identifiable, Codable {
    case system
    case zhHans = "zh-Hans"
    case en = "en"

    var id: String { rawValue }

    /// Any Chinese system language uses Simplified Chinese; everything else uses English.
    static func resolved(preference: AppLanguage, preferredLanguages: [String]) -> AppLanguage {
        switch preference {
        case .zhHans, .en:
            return preference
        case .system:
            let first = preferredLanguages.first?.lowercased() ?? "en"
            return first.hasPrefix("zh") ? .zhHans : .en
        }
    }

    static var current: AppLanguage {
        let stored = AppLanguage(rawValue: UserDefaults.standard.string(forKey: "appLanguage") ?? "") ?? .system
        return resolved(preference: stored, preferredLanguages: Locale.preferredLanguages)
    }

    var locale: Locale {
        switch self {
        case .zhHans: return Locale(identifier: "zh-Hans")
        case .en: return Locale(identifier: "en")
        case .system: return Self.resolved(preference: .system, preferredLanguages: Locale.preferredLanguages).locale
        }
    }
}

/// Looks up a user-visible string in the language chosen in Settings. Every non-view string goes through this.
func L(_ resource: LocalizedStringResource) -> String {
    var localized = resource
    localized.locale = AppLanguage.current.locale
    return String(localized: localized)
}

enum ProviderSwitch {
    enum Decision: Equatable {
        case switchTo(ModelProvider)
        case needsConsent(ModelProvider)
    }

    /// Switching to OpenAI sends resume, JD and transcripts off the device, so it needs explicit consent.
    static func decide(current: ModelProvider, requested: ModelProvider, consent: Bool) -> Decision {
        if requested == .openAI && !consent { return .needsConsent(requested) }
        return .switchTo(requested)
    }
}

@MainActor
final class AppSettings: ObservableObject {
    @Published var provider: ModelProvider { didSet { save("provider", provider.rawValue) } }
    @Published var serverURL: String { didSet { save("serverURL", serverURL) } }
    @Published var modelID: String { didSet { save("modelID", modelID) } }
    @Published var accessToken: String { didSet { KeychainSecret.store(accessToken) } }
    @Published var openAIModelID: String { didSet { save("openAIModelID", openAIModelID) } }
    /// Catalog id of the downloaded model `.onDevice` runs; empty means nothing selected.
    @Published var onDeviceModelID: String { didSet { save("onDeviceModelID", onDeviceModelID) } }
    @Published var openAIKey: String { didSet { KeychainSecret.store(openAIKey, account: KeychainSecret.openAIAccount) } }
    @Published var openAIConsent: Bool { didSet { save("openAIConsent", openAIConsent) } }
    @Published var jobTitle: String { didSet { save("jobTitle", jobTitle) } }
    /// Id of the active job in `Jobs.json`; empty means "not chosen yet".
    @Published var activeJobID: String { didSet { save("activeJobID", activeJobID) } }
    @Published var jobDescription: String { didSet { save("jobDescription", jobDescription) } }
    @Published var jobDescriptionFilename: String { didSet { save("jobDescriptionFilename", jobDescriptionFilename) } }
    @Published var resumeNotes: String { didSet { save("resumeNotes", resumeNotes) } }
    @Published var resumeNotesFilename: String { didSet { save("resumeNotesFilename", resumeNotesFilename) } }
    @Published var strictMode: Bool { didSet { save("strictMode", strictMode) } }
    @Published var speakQuestions: Bool { didSet { save("speakQuestions", speakQuestions) } }
    @Published var showModelAnswer: Bool { didSet { save("showModelAnswer", showModelAnswer) } }
    @Published var allowNetworkSpeech: Bool { didSet { save("allowNetworkSpeech", allowNetworkSpeech) } }
    @Published var targetQuestions: Int { didSet { save("targetQuestions", targetQuestions) } }
    @Published var appLanguage: AppLanguage { didSet { save("appLanguage", appLanguage.rawValue) } }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        let d = defaults
        self.defaults = defaults
        provider = ModelProvider(rawValue: d.string(forKey: "provider") ?? "") ?? .local
        serverURL = d.string(forKey: "serverURL") ?? recommendedServerURL
        modelID = d.string(forKey: "modelID") ?? ""
        accessToken = KeychainSecret.read() ?? ""
        openAIModelID = d.string(forKey: "openAIModelID") ?? ""
        onDeviceModelID = d.string(forKey: "onDeviceModelID") ?? ""
        openAIKey = KeychainSecret.read(account: KeychainSecret.openAIAccount) ?? ""
        openAIConsent = d.object(forKey: "openAIConsent") as? Bool ?? false
        jobTitle = d.string(forKey: "jobTitle") ?? "IKEA Country Replenishment & Inventory Leader"
        activeJobID = d.string(forKey: "activeJobID") ?? ""
        jobDescription = d.string(forKey: "jobDescription") ?? ""
        jobDescriptionFilename = d.string(forKey: "jobDescriptionFilename") ?? ""
        resumeNotes = d.string(forKey: "resumeNotes") ?? ""
        resumeNotesFilename = d.string(forKey: "resumeNotesFilename") ?? ""
        strictMode = d.object(forKey: "strictMode") as? Bool ?? true
        speakQuestions = d.object(forKey: "speakQuestions") as? Bool ?? true
        showModelAnswer = d.object(forKey: "showModelAnswer") as? Bool ?? false
        allowNetworkSpeech = d.object(forKey: "allowNetworkSpeech") as? Bool ?? false
        targetQuestions = d.object(forKey: "targetQuestions") as? Int ?? 6
        appLanguage = AppLanguage(rawValue: d.string(forKey: "appLanguage") ?? "") ?? .system
    }

    private func save(_ name: String, _ value: Any) {
        defaults.set(value, forKey: name)
    }
}

enum KeychainSecret {
    private static let service = "net.icuai.interviewspeakingcoach"
    static let localAccount = "local-model-api-key"
    static let openAIAccount = "openai-api-key"

    static func read(account: String = localAccount) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let bytes = result as? Data else { return nil }
        return String(data: bytes, encoding: .utf8)
    }

    static func store(_ value: String, account: String = localAccount) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        if value.isEmpty {
            SecItemDelete(query as CFDictionary)
            return
        }
        let data = Data(value.utf8)
        let status = SecItemUpdate(query as CFDictionary,
                                   [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var create = query
            create[kSecValueData as String] = data
            SecItemAdd(create as CFDictionary, nil)
        }
    }
}
