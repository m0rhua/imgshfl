import SwiftUI
import imgshflCore

enum InterfaceLanguage: String, CaseIterable, Identifiable {
    case system, de, en, fr, es
    var id: String { rawValue }
    static let key = "interfaceLanguage"

    var resolved: InterfaceLanguage {
        guard self == .system else { return self }
        for identifier in Locale.preferredLanguages {
            let code = Locale(identifier: identifier).language.languageCode?.identifier ?? ""
            if let language = Self(rawValue: code), language != .system { return language }
        }
        return .en
    }

    var name: String {
        switch self {
        case .system: "macOS"
        case .de: "Deutsch"
        case .en: "English"
        case .fr: "Français"
        case .es: "Español"
        }
    }
}

/// Read the chosen localization explicitly so changing it does not require restarting.
struct AppText: Sendable {
    let language: InterfaceLanguage
    var locale: Locale { Locale(identifier: language.rawValue) }
    private static let tables: [InterfaceLanguage: [String: String]] = {
        var result: [InterfaceLanguage: [String: String]] = [:]
        for item in InterfaceLanguage.allCases where item != .system {
            guard let path = Bundle.main.resourceURL?.appendingPathComponent(item.rawValue + ".lproj")
                .appendingPathComponent("Localizable.strings"),
                  let bytes = try? Data(contentsOf: path),
                  let table = try? PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String: String]
            else { continue }
            result[item] = table
        }
        return result
    }()

    init(_ choice: InterfaceLanguage) {
        language = choice.resolved
    }

    func callAsFunction(_ key: String, _ arguments: String...) -> String {
        let template = Self.tables[language]?[key] ?? key
        if arguments.isEmpty { return template }
        return String(format: template, locale: locale, arguments: arguments)
    }

    func problem(_ issue: FileIssue) -> String {
        if case .io(let code) = issue { return self("Dateizugriff fehlgeschlagen (Fehler %@).", String(code)) }
        return self(issue.message)
    }

    func selection(_ item: Selection) -> String {
        guard item.url == nil else { return item.label }
        if item.label == "Datei" { return self("Datei") }
        if item.label.hasPrefix("Datei "), let number = Int(item.label.dropFirst(6)) {
            return self("Datei %@", String(number))
        }
        return item.label
    }
}

private struct AppTextKey: EnvironmentKey {
    static let defaultValue = AppText(.system)
}

extension EnvironmentValues {
    var appText: AppText {
        get { self[AppTextKey.self] }
        set { self[AppTextKey.self] = newValue }
    }
}

struct LanguagePicker: View {
    @Binding var selection: InterfaceLanguage
    var body: some View {
        let t = AppText(selection)
        Picker(t("Sprache"), selection: $selection) {
            ForEach(InterfaceLanguage.allCases) { item in
                Text(item == .system ? t("Wie macOS") + " · " + item.resolved.name : item.name).tag(item)
            }
        }
    }
}

struct WelcomeView: View {
    let model: WorkspaceModel
    @ViewState private var choice = InterfaceLanguage.system
    var body: some View {
        let t = AppText(choice)
        VStack(alignment: .leading, spacing: 16) {
            Label(t("Sprache auswählen"), systemImage: "globe")
                .font(.title2.weight(.semibold))
            LanguagePicker(selection: $choice).labelsHidden()
                .accessibilityLabel(t("Sprache"))
                .controlSize(.large).frame(maxWidth: .infinity)
            Text(t("Du kannst die Sprache jederzeit in den Einstellungen ändern."))
                .foregroundStyle(.secondary).lineLimit(2, reservesSpace: true)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(t("Weiter")) { model.setLanguage(choice) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 380)
        .environment(\.locale, t.locale)
        .interactiveDismissDisabled()
    }
}
