import SwiftUI
import imgshflCore
import UniformTypeIdentifiers

struct WorkspaceView: View {
    private static let exampleBaseName = "IMG_1234"

    @Environment(\.appText) private var t
    @Bindable var model: WorkspaceModel
    @Binding var menu: CommandState
    @ViewState private var targeted = false
    @ViewState private var details: FileRow?
    @ViewState private var previewHost = PreviewHost()

    var body: some View {
        VStack(spacing: 16) {
            modeBar
            if model.rows.isEmpty && !model.busy {
                EmptyDropArea(targeted: targeted, pick: model.choose)
            } else {
                workArea
            }
            VStack(alignment: .leading, spacing: 0) {
                if model.converting { exportBar } else { schemeBar }
            }
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        }
        .padding(.horizontal, 22).padding(.bottom, 14).padding(.top, 16)
        .frame(minWidth: 506, minHeight: 440)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay { PreviewLayer(host: previewHost).allowsHitTesting(false) }
        .navigationSubtitle(Text(verbatim: "Rename. Randomize. Convert."))
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if !model.rows.isEmpty {
                    Button(action: model.choose) {
                        Label(model.editing ? t("Hinzufügen") : t("Neue Auswahl"), systemImage: "plus")
                    }
                    .help(t("Bilder auswählen (⌘O)"))
                    .disabled(model.busy)
                }
                Button { model.showHelp = true } label: {
                    Label(t("imgshfl-Hilfe"), systemImage: "questionmark.circle")
                }
                .help(t("Hilfe (⌘?)"))
            }
        }
        .contentShape(Rectangle())
        .onChange(of: CommandState(model), initial: true) { _, value in menu = value }
        .onDrop(of: [.fileURL], isTargeted: $targeted, perform: model.drop)
        .onExitCommand {
            guard details == nil, !model.showWelcome, !model.showHelp,
                  !model.showUndoQuestion, model.notice == nil else { return }
            if model.busy { model.cancel() }
            else { model.selected = [] }
        }
        .sheet(isPresented: Binding(get: { model.showWelcome }, set: { _ in })) {
            WelcomeView(model: model)
        }
        .sheet(isPresented: $model.showHelp) { HelpView() }
        .sheet(item: $details) { row in FileDetails(row: row, reverse: model.phase == .undo) }
        .alert(t("Hinweis"), isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
            Button("OK") { model.notice = nil }
        } message: { Text(model.notice ?? "") }
        .alert(t("Letzten Vorgang rückgängig machen?"), isPresented: $model.showUndoQuestion) {
            Button(t("Abbrechen"), role: .cancel) {}
            Button(t("Rückgängig"), action: model.restore)
        } message: { Text(t("Die aktuelle Vorschau wird geschlossen. Die darin gezeigten Vorschläge werden verworfen.")) }
    }

    private var modeBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { modePicker; Spacer(minLength: 0); formatSlot }
            VStack(alignment: .leading, spacing: 10) { modePicker; formatSlot }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .disabled(model.busy)
    }

    private var modePicker: some View {
        Picker(t("Aktion"), selection: Binding(get: { model.converting }, set: {
            model.configure(converting: $0, options: model.options)
        })) {
            Text(t("Umbenennen")).tag(false)
            Text(t("Konvertieren")).tag(true)
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        .frame(width: 216)
        #if APP_INTEGRATION_TEST
        .background(LayoutMarker(id: "mode"))
        #endif
        .accessibilityLabel(t("Aktion"))
        .accessibilityHint(t("Bilder umbenennen und konvertieren"))
    }

    private func option<Value>(_ key: WritableKeyPath<Conversion, Value>) -> Binding<Value> {
        Binding(get: { model.options[keyPath: key] }, set: { value in
            var copy = model.options
            copy[keyPath: key] = value
            model.configure(converting: true, options: copy)
        })
    }

    // Reserve the same row for every format, including those with no quality setting.
    private var formatSlot: some View {
        HStack(spacing: 16) {
            if model.converting {
                Picker(t("Format"), selection: option(\.format)) {
                    ForEach(OutputFormat.allCases, id: \.self) { Text($0.label).tag($0) }
                }.frame(width: 132)
                #if APP_INTEGRATION_TEST
                .background(LayoutMarker(id: "format"))
                #endif
                if model.options.format.adjustableQuality {
                    Picker(t("Qualität"), selection: option(\.quality)) {
                        ForEach(Conversion.Quality.allCases.filter {
                            $0 != .lossless || model.options.format == .webp
                        }, id: \.self) { Text(t($0.label)).tag($0) }
                    }.frame(width: 174)
                }
            }
        }
        .frame(width: 322, height: 24, alignment: .leading)
    }

    private var exportBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Picker(t("Dateiname"), selection: option(\.useScheme)) {
                    Text(t("Originalname")).tag(false)
                    Text(t("Namensschema")).tag(true)
                }.frame(width: 260)
                #if APP_INTEGRATION_TEST
                .background(LayoutMarker(id: "name"))
                #endif
                let format = model.options.format
                let target = model.exampleTarget ?? (model.options.useScheme
                    ? model.scheme.example(for: format)
                    : "\(Self.exampleBaseName).\(format.rawValue)")
                Text(verbatim: target).lineLimit(1).truncationMode(.middle).help(target)
                Spacer(minLength: 0)
                if model.options.useScheme {
                    SettingsLink { Image(systemName: "gearshape").frame(width: 20, height: 16) }
                        .help(t("Namensschema bearbeiten (⌘,)")).accessibilityLabel(t("Einstellungen"))
                }
            }
            .frame(height: 24)
            .disabled(model.busy)
            Text(model.options.format == .jpeg
                 ? t("Neue Kopie im selben Ordner · Ohne Fotometadaten · Transparenz wird weiß")
                 : t("Neue Kopie im selben Ordner · Ohne Fotometadaten · Original bleibt erhalten"))
                .font(.callout).foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var workArea: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let activity = model.activity {
                VStack(spacing: 4) {
                    HStack {
                        Text(model.stopping ? t("Wird gestoppt …") : t(activity.rawValue)).font(.headline)
                        Spacer()
                        if activity != .drop { Text(model.progress, format: .percent).monospacedDigit() }
                        Button(t("Stoppen"), action: model.cancel).disabled(model.stopping)
                    }
                    if activity == .drop { ProgressView().progressViewStyle(.linear) }
                    else { ProgressView(value: model.progress) }
                }
                .frame(minHeight: 38)
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack { summary.fixedSize(); Spacer(); actions.fixedSize() }
                    VStack(alignment: .leading, spacing: 8) { summary; actions }
                }
                .frame(minHeight: 38)
                if !model.folderRequests.isEmpty { folderAccess }
            }
            if !model.rows.isEmpty {
                FileTable(model: model, details: $details, previewHost: previewHost)
                    #if APP_INTEGRATION_TEST
                    .background(LayoutMarker(id: "table"))
                    #endif
                    .disabled(model.busy)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(nsColor: .separatorColor), lineWidth: 1))
            } else { Spacer() }
        }
        .overlay {
            if targeted && !model.busy {
                RoundedRectangle(cornerRadius: 12).fill(Color.accentColor.opacity(0.10))
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
    }

    private var previewSummary: String {
        let c = model.counts
        let skipped = c.skipped - c.needsAccess
        var parts = [t("%@ bereit", String(c.ready))]
        if c.needsAccess > 0 { parts.append(t("%@ ohne Zugriff", String(c.needsAccess))) }
        if skipped > 0 { parts.append(t("%@ übersprungen", String(skipped))) }
        if c.failed > 0 { parts.append(t("%@ Fehler", String(c.failed))) }
        return parts.joined(separator: " · ")
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 3) {
            if model.phase == .preview {
                Text(t("%@ ausgewählt", String(model.counts.total))).font(.headline)
                Text(previewSummary)
                    .foregroundStyle(.secondary)
            } else {
                let label = model.phase == .undo ? "%@ wiederhergestellt" : (model.converting ? "%@ konvertiert" : "%@ umbenannt")
                Text([t(label, String(model.counts.success)), t("%@ übersprungen", String(model.counts.skipped)),
                      t("%@ Fehler", String(model.counts.failed))].joined(separator: " · "))
                    .font(.headline)
                if model.counts.ready > 0 {
                    Text(t("Prüfe die ausstehenden Namen vor der Bestätigung.")).foregroundStyle(.secondary)
                } else if model.canUndo {
                    Text(t("Rückgängig bis zum nächsten erfolgreichen Stapel oder Beenden."))
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .monospacedDigit()
    }

    @ViewBuilder private var actions: some View {
        HStack(spacing: 9) {
            if model.editing && !model.selected.isEmpty {
                Button(t("Entfernen")) { model.remove(model.selected) }
                    .help(t("Aus der Vorschau entfernen. Die Dateien bleiben erhalten."))
            } else {
                Button(model.phase == .preview ? t("Leeren") : t("Fertig"), action: model.clear)
            }
            if model.canUndo && !model.editing {
                Button(action: model.requestUndo) {
                    Label(t("Rückgängig"), systemImage: "arrow.uturn.backward")
                }
                .help(t("Letzte Umbenennung rückgängig machen (⌘Z)"))
            }
            if model.canApply || (model.editing && model.folderRequests.isEmpty) {
                let n = model.counts.ready
                let label = model.converting
                    ? (n == 1 ? t("1 Bild konvertieren") : t("%@ Bilder konvertieren", String(n)))
                    : (n == 1 ? t("1 Bild umbenennen") : t("%@ Bilder umbenennen", String(n)))
                Button(label, action: model.apply)
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.canApply)
                    .help(model.converting ? t("Kopien erstellen (⌘↩)") : t("Die angezeigten Namen übernehmen (⌘↩)"))
            }
        }
    }

    private var folderAccess: some View {
        HStack(spacing: 10) {
            Image(systemName: "folder.badge.gearshape").font(.title2).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(t("Ordnerzugriff erforderlich")).fontWeight(.medium)
                Text(model.folderRequests.count == 1
                     ? t("Gib den Ordner „%@“ für diese Auswahl frei.", model.folderRequests[0].lastPathComponent)
                     : t("Für %@ Ordner fehlt die Freigabe.", String(model.folderRequests.count)))
                    .foregroundStyle(.secondary).lineLimit(2).truncationMode(.middle)
            }
            Spacer(minLength: 0)
            if let only = model.folderRequests.first, model.folderRequests.count == 1 {
                Button(t("Ordner freigeben …")) { model.grant(only) }.buttonStyle(.borderedProminent)
            } else {
                Menu(t("Ordner freigeben …")) {
                    ForEach(model.folderRequests, id: \.self) { url in
                        Button(url.path) { model.grant(url) }
                    }
                }.fixedSize()
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }

    private var schemeBar: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    Text(t("Namensschema")).font(.headline)
                    Text(t("·  %@ Zeichen  ·  %@", String(model.scheme.length), model.scheme.groups))
                        .font(.callout).foregroundStyle(.secondary)
                }
                HStack(spacing: 10) {
                    if model.rows.isEmpty {
                        Text(verbatim: "\(Self.exampleBaseName).JPG").foregroundStyle(.secondary)
                        Image(systemName: "arrow.right").font(.callout).foregroundStyle(.secondary)
                    }
                    ExampleName(scheme: model.scheme, target: model.exampleTarget)
                }.lineLimit(1)
            }
            Spacer(minLength: 0)
            if model.canUndo && model.phase == .preview {
                Button(action: model.requestUndo) {
                    Image(systemName: "arrow.uturn.backward").frame(width: 22, height: 22)
                }
                .accessibilityLabel(t("Letztes Umbenennen rückgängig machen"))
                .help(t("Rückgängig (⌘Z)"))
            }
            SettingsLink { Label(t("Einstellungen"), systemImage: "gearshape") }
                .help(t("Einstellungen (⌘,)"))
                .disabled(model.busy)
        }
    }
}

struct ExampleName: View {
    @Environment(\.appText) private var t
    let scheme: NamingScheme
    var target: String? = nil
    var body: some View {
        let name = target ?? scheme.example()
        let suffix = name.dropFirst(scheme.stem.count)
        let code = String(suffix.prefix(scheme.length))
        HStack(spacing: 0) {
            Text(verbatim: scheme.stem).truncationMode(.middle)
            Text(verbatim: code).font(.system(.body, design: .monospaced).weight(.medium))
                .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 3))
            Text(verbatim: String(suffix.dropFirst(scheme.length)))
        }
        .lineLimit(1)
        .help(name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(t("Beispiel %@", name))
    }
}

private struct EmptyDropArea: View {
    @Environment(\.appText) private var t
    let targeted: Bool
    let pick: () -> Void
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 49, weight: .regular))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
                .padding(.bottom, 17)
            Text(targeted ? t("Bilder hier ablegen") : t("Bilder hierher ziehen"))
                .font(.system(size: 20, weight: .semibold))
            Text(t("JPG, PNG, HEIC, RAW und weitere Formate"))
                .foregroundStyle(.secondary).padding(.top, 6)
            Button(t("Bilder auswählen …"), action: pick)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .help(t("Bilder im Finder auswählen (⌘O)"))
                .padding(.top, 23)
        }
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            let frame = RoundedRectangle(cornerRadius: 20, style: .continuous)
            frame.fill(Color(nsColor: .controlBackgroundColor))
            if !opaque { frame.fill(Color.accentColor.opacity(targeted ? 0.13 : 0.028)) }
            frame.strokeBorder(Color.accentColor.opacity(targeted ? 1 : 0.48),
                               style: StrokeStyle(lineWidth: targeted ? 2 : 1.4, lineCap: .round, dash: targeted ? [] : [6, 6]))
        }
    }
}
