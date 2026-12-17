import Foundation

public struct NamingScheme: Codable, Equatable, Sendable {
    public enum Separator: String, Codable, CaseIterable, Sendable {
        case underscore = "_", hyphen = "-", none = ""
    }

    public var prefix = "imgshfl"
    public var separator: Separator = .underscore
    public var length = 8
    public var lowercase = true
    public var uppercase = false
    public var digits = true

    public init() {}

    public var alphabet: [UInt8] {
        let letters = (lowercase ? "abcdefghijklmnopqrstuvwxyz" : "")
            + (uppercase ? "ABCDEFGHIJKLMNOPQRSTUVWXYZ" : "")
            + (digits ? "0123456789" : "")
        return Array(letters.utf8)
    }

    public var validationError: String? {
        if prefix.unicodeScalars.contains(where: {
            $0 == "/" || $0 == ":" || $0.properties.generalCategory == .control
                || $0.properties.isBidiControl || $0 == "\u{2028}" || $0 == "\u{2029}"
        }) {
            return "Entferne Schrägstriche, Doppelpunkte und Steuerzeichen aus dem Präfix."
        }
        if prefix.trimmingCharacters(in: .whitespaces).unicodeScalars.first == "." {
            return "Ein Punkt am Anfang würde die Bilder im Finder ausblenden."
        }
        if !(4...32).contains(length) { return "Wähle 4 bis 32 Zeichen." }
        if alphabet.isEmpty { return "Wähle mindestens eine Zeichengruppe." }
        // Reserve the period and the longest supported extension (.jpeg, .webp, …).
        if stem.utf8.count + length + 5 > 255 {
            return "Das Präfix ist zu lang. Kürze es für die Dateiendung."
        }
        return nil
    }

    public var stem: String {
        guard !prefix.trimmingCharacters(in: .whitespaces).isEmpty else { return "" }
        let marker = separator.rawValue
        return prefix.hasSuffix(marker) ? prefix : prefix + marker
    }

    public var groups: String {
        [lowercase ? "a–z" : nil, uppercase ? "A–Z" : nil, digits ? "0–9" : nil]
            .compactMap { $0 }.joined(separator: ", ")
    }

    public func example(for format: OutputFormat = .jpeg) -> String {
        let sample = Array("k8m2x9q4h6v3b7w1p5n0a2z4u9f6c1r3".utf8)
        let allowed = alphabet
        guard !allowed.isEmpty, (4...32).contains(length) else { return "—" }
        let code = sample.prefix(length).map { byte -> UInt8 in
            if allowed.contains(byte) { return byte }
            if byte >= 97, uppercase { return byte - 32 }
            return allowed[Int(byte) % allowed.count]
        }
        return stem + String(decoding: code, as: UTF8.self) + "." + format.rawValue
    }
}

public struct NameGenerator: Sendable {
    let stem: String
    let alphabet: [UInt8]
    let length: Int

    public init?(_ scheme: NamingScheme) {
        guard scheme.validationError == nil else { return nil }
        stem = scheme.stem
        alphabet = scheme.alphabet
        length = scheme.length
    }

    public func name<R: RandomNumberGenerator>(extension ext: String, using rng: inout R) -> String {
        let code = (0..<length).map { _ in alphabet[Int.random(in: alphabet.indices, using: &rng)] }
        return stem + String(decoding: code, as: UTF8.self) + "." + ext.lowercased()
    }

    func capacity(caseSensitive: Bool) -> Int {
        let base = caseSensitive ? alphabet.count : Set(alphabet.map { $0 < 65 ? $0 : $0 | 32 }).count
        var total = 1
        for _ in 0..<length {
            let (n, overflow) = total.multipliedReportingOverflow(by: base)
            if overflow { return .max }
            total = n
        }
        return total
    }
}

public struct SettingsStore {
    private let defaults: UserDefaults
    private let key = "nameScheme.v1"

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func load() -> NamingScheme {
        guard let data = defaults.data(forKey: key),
              let scheme = try? JSONDecoder().decode(NamingScheme.self, from: data),
              scheme.validationError == nil else { return NamingScheme() }
        return scheme
    }

    @discardableResult
    public func save(_ scheme: NamingScheme) -> Bool {
        guard scheme.validationError == nil, let data = try? JSONEncoder().encode(scheme) else { return false }
        defaults.set(data, forKey: key)
        return true
    }
}
