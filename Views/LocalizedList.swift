import Foundation

/// Joins items shown in one line, using the Chinese enumeration comma in Chinese and ", " in English.
func joinedList(_ items: [String]) -> String {
    items.joined(separator: AppLanguage.current == .zhHans ? "、" : ", ")
}
