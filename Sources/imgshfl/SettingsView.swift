import SwiftUI
import imgshflCore

struct SettingsView: View {
    let model: WorkspaceModel
    @ViewState private var language = InterfaceLanguage.system
    private var t: AppText { AppText(language) }
    @ViewState private var draft = NamingScheme()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                Section { LanguagePicker(selection: $language) }
                Section(t("Namensschema")) {
                    TextField(t("Präfix"), text: $draft.prefix, prompt: Text(t("Ohne Präfix")))
                        .autocorrectionDisabled()
                    Picker(t("Trennzeichen"), selection: $draft.separator) {
                        Text(t("Unterstrich _")).tag(NamingScheme.Separator.underscore)
                        Text(t("Bindestrich -")).tag(NamingScheme.Separator.hyphen)
                        Text(t("Keines")).tag(NamingScheme.Separator.none)
                    }
                    Stepper(t("Codelänge  ·  %@ Zeichen", String(draft.length)), value: $draft.length, in: 4...32)
                        .monospacedDigit()
                }
                Section(t("Zeichen für den Zufallscode")) {
                    Toggle(t("Kleinbuchstaben  a–z"), isOn: $draft.lowercase)
                        .disabled(!draft.uppercase && !draft.digits)
                    Toggle(t("Großbuchstaben  A–Z"), isOn: $draft.uppercase)
                        .disabled(!draft.lowercase && !draft.digits)
                    Toggle(t("Ziffern  0–9"), isOn: $draft.digits)
                        .disabled(!draft.lowercase && !draft.uppercase)
                }
                Section(t("Beispiel")) {
                    if let error = draft.validationError {
                        Label(t(error), systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
                    } else { ExampleName(scheme: draft) }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Button(t("Standardwerte")) { draft = NamingScheme(); language = .system }
                Spacer()
                Button(t("Abbrechen")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(t("Speichern")) {
                    model.setLanguage(language)
                    model.save(draft)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(draft.validationError != nil || model.busy)
            }.padding(16)
        }
        .frame(width: 490, height: 572)
        .environment(\.appText, t)
        .environment(\.locale, t.locale)
        .onAppear { draft = model.scheme; language = model.language }
        .onExitCommand { dismiss() }
    }
}

struct HelpView: View {
    @Environment(\.appText) private var t
    @Environment(\.dismiss) private var dismiss
    @ViewState private var showLicenses = false
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(t("imgshfl-Hilfe")).font(.title2.weight(.semibold))
            help(t("Bilder hinzufügen"), t("Ziehe Bilder ins Fenster oder wähle sie mit ⌘O aus. Für neue Dateien und Namen kann macOS die Freigabe des jeweiligen Ordners verlangen."))
            help(t("Umbenennen"), t("Das Namensschema bestimmt Präfix und Zufallscode. Endungen werden kleingeschrieben. Mit ⌘Z stellst du die Namen des letzten Stapels bis zum Beenden wieder her."))
            help(t("Konvertieren"), t("Wähle ein Zielformat und den Dateinamen. Die neue Kopie liegt neben dem Original. Du kannst dieselben Bilder in weitere Formate exportieren. ⌘Z gilt nur für Umbenennungen."))
            help(t("Bildqualität"), t("Kopien verwenden 8 Bit pro Kanal und sRGB. Die Ausrichtung wird angewandt. Fotometadaten, Ebenen und HDR gehen nicht in die Kopie über. JPEG erhält einen weißen Hintergrund. Animationen und mehrseitige Bilder werden ausgelassen."))
            help(t("Vorschau bestätigen"), t("Halte den Zeiger über ein Miniaturbild, um es zu vergrößern. Mit ⌘↩ bestätigst du alle bereiten Zeilen. „Entfernen“ nimmt nur den Vorschlag aus der Liste. Für belegte Namen ist eine neue Bestätigung nötig."))
            Divider()
            HStack {
                Text(verbatim: "\(version) \(t("Beta")) · \(t("Autor")) m0rhua").font(.callout).foregroundStyle(.secondary)
                Button(t("Lizenzen")) { showLicenses = true }.buttonStyle(.link)
                Spacer()
                Button(t("Schließen")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .frame(width: 452)
        .padding(22)
        .onExitCommand { dismiss() }
        .sheet(isPresented: $showLicenses) { LicenseView() }
    }

    private func help(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.headline)
            Text(detail).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct LicenseView: View {
    @Environment(\.appText) private var t
    @Environment(\.dismiss) private var dismiss
    private var notices: String {
        guard let url = Bundle.main.url(forResource: "Licenses", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return t("Die Lizenztexte liegen dem Quellcode bei.")
        }
        return text
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(t("Open-Source-Lizenzen")).font(.title2.weight(.semibold))
            ScrollView {
                Text(verbatim: notices).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack { Spacer(); Button(t("Schließen")) { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(22).frame(width: 540, height: 440).onExitCommand { dismiss() }
    }
}
