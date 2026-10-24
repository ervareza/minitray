import Foundation

/// Localized UI text. The English source text is the key; translations live in Resources/*.lproj.
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}
