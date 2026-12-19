import Foundation

/// Locale.preferredLanguages accounts for the per-app override. Do not use
/// AppLocale here: it also serves Russian translations to other languages.
public enum PaidAccess {
    public static func allowed(_ preferred: [String] = Locale.preferredLanguages) -> Bool {
        guard let first = preferred.first else { return false }
        return first.prefix { $0 != "-" && $0 != "_" }.lowercased() == "ru"
    }
}
