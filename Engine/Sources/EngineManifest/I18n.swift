import Foundation

/// `__MSG_key__` substitution from `_locales`.
///
/// Chrome substitutes these at load time. The converter needs the literal text,
/// because the app name, bundle id and output directory are derived from it —
/// without this they become `__MSG_extName___Safari`.
public enum I18n {
    /// Lenient: `default_locale`, then English variants, then any locale present.
    ///
    /// Right for deriving a human label, where a real name in the wrong language
    /// beats a literal token.
    public static func resolve(_ value: String, root: URL, defaultLocale: String?) -> String? {
        guard let key = referenceKey(value) else { return value }
        let locales = availableLocales(root: root)
        let preferred = [defaultLocale, "en", "en_US", "en_GB"].compactMap { $0 }
        var seen = Set<String>()
        for locale in preferred + locales where seen.insert(locale).inserted {
            if let message = message(for: key, locale: locale, root: root) { return message }
        }
        return nil
    }

    /// Strict: `default_locale` only.
    ///
    /// Chrome substitutes manifest placeholders **only** from the default
    /// locale's `messages.json`; it does not apply the runtime UI-locale fallback
    /// to manifest fields. A key present in `en` but missing from `de` is not
    /// substituted — Chrome and Safari render the literal token. The lenient
    /// lookup would find the `en` value and hide that, so correctness checks must
    /// use this one.
    public static func resolveStrict(_ value: String, root: URL, defaultLocale: String?) -> String? {
        guard let key = referenceKey(value) else { return value }
        guard let defaultLocale else { return nil }
        return message(for: key, locale: defaultLocale, root: root)
    }

    /// The key inside `__MSG_key__`, lowercased, or nil when the value is not a
    /// reference at all.
    static func referenceKey(_ value: String) -> String? {
        guard value.hasPrefix("__MSG_"), value.hasSuffix("__"), value.count > 8 else { return nil }
        let start = value.index(value.startIndex, offsetBy: 6)
        let end = value.index(value.endIndex, offsetBy: -2)
        let key = String(value[start..<end])
        return key.isEmpty ? nil : key.lowercased()
    }

    static func availableLocales(root: URL) -> [String] {
        let directory = root.appendingPathComponent("_locales", isDirectory: true)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return names.sorted()
    }

    /// Message names are case-insensitive, matching Chrome.
    static func message(for key: String, locale: String, root: URL) -> String? {
        let path = root
            .appendingPathComponent("_locales", isDirectory: true)
            .appendingPathComponent(locale, isDirectory: true)
            .appendingPathComponent("messages.json")
        guard let text = try? String(contentsOf: path, encoding: .utf8),
              let document = try? JSONC.parse(text),
              case .object(let pairs) = document else {
            return nil
        }
        for (name, value) in pairs where name.lowercased() == key {
            guard let message = value["message"]?.stringValue else { return nil }
            let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        return nil
    }
}
