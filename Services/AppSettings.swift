import Foundation
import Combine
import Security

#if os(iOS)
// Fred's Mac running LM Studio on the home LAN; change in Settings if its IP changes.
private let recommendedServerURL = "http://192.168.1.249:1234/v1"
#else
private let recommendedServerURL = "http://127.0.0.1:1234/v1"
#endif

@MainActor
final class AppSettings: ObservableObject {
    @Published var serverURL: String { didSet { save("serverURL", serverURL) } }
    @Published var modelID: String { didSet { save("modelID", modelID) } }
    @Published var accessToken: String { didSet { KeychainSecret.store(accessToken) } }
    @Published var jobTitle: String { didSet { save("jobTitle", jobTitle) } }
    @Published var jobDescription: String { didSet { save("jobDescription", jobDescription) } }
    @Published var jobDescriptionFilename: String { didSet { save("jobDescriptionFilename", jobDescriptionFilename) } }
    @Published var resumeNotes: String { didSet { save("resumeNotes", resumeNotes) } }
    @Published var resumeNotesFilename: String { didSet { save("resumeNotesFilename", resumeNotesFilename) } }
    @Published var strictMode: Bool { didSet { save("strictMode", strictMode) } }
    @Published var speakQuestions: Bool { didSet { save("speakQuestions", speakQuestions) } }
    @Published var showModelAnswer: Bool { didSet { save("showModelAnswer", showModelAnswer) } }
    @Published var allowNetworkSpeech: Bool { didSet { save("allowNetworkSpeech", allowNetworkSpeech) } }
    @Published var targetQuestions: Int { didSet { save("targetQuestions", targetQuestions) } }

    init() {
        let d = UserDefaults.standard
        serverURL = d.string(forKey: "serverURL") ?? recommendedServerURL
        modelID = d.string(forKey: "modelID") ?? ""
        accessToken = KeychainSecret.read() ?? ""
        jobTitle = d.string(forKey: "jobTitle") ?? "IKEA Country Replenishment & Inventory Leader"
        jobDescription = d.string(forKey: "jobDescription") ?? ""
        jobDescriptionFilename = d.string(forKey: "jobDescriptionFilename") ?? ""
        resumeNotes = d.string(forKey: "resumeNotes") ?? ""
        resumeNotesFilename = d.string(forKey: "resumeNotesFilename") ?? ""
        strictMode = d.object(forKey: "strictMode") as? Bool ?? true
        speakQuestions = d.object(forKey: "speakQuestions") as? Bool ?? true
        showModelAnswer = d.object(forKey: "showModelAnswer") as? Bool ?? false
        allowNetworkSpeech = d.object(forKey: "allowNetworkSpeech") as? Bool ?? false
        targetQuestions = d.object(forKey: "targetQuestions") as? Int ?? 6
    }

    private func save(_ name: String, _ value: Any) {
        UserDefaults.standard.set(value, forKey: name)
    }
}

enum KeychainSecret {
    private static let service = "net.icuai.interviewspeakingcoach"
    private static let account = "local-model-api-key"

    static func read() -> String? {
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

    static func store(_ value: String) {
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
