import SwiftUI
import imgshflCore

private extension RowState {
    var label: String {
        switch self {
        case .ready: "Bereit"
        case .retry: "Erneut prüfen"
        case .needsAccess: "Zugriff fehlt"
        case .skipped(.duplicate): "Doppelt"
        case .skipped(.unsupported): "Kein Bild"
        case .skipped(.mismatch): "Falsches Format"
        case .skipped(.taken): "Belegt"
        case .skipped(.alreadyConverted): "Schon im Format"
        case .skipped(.multipleImages): "Mehrere Bilder"
        case .skipped: "Übersprungen"
        case .failed: "Fehler"
        case .renamed: "Umbenannt"
        case .converted: "Konvertiert"
        case .restored: "Zurückgesetzt"
        }
    }

    var symbol: String {
        switch self {
        case .ready: "checkmark.circle"
        case .retry: "arrow.triangle.2.circlepath"
        case .needsAccess: "lock"
        case .skipped: "minus.circle"
        case .failed: "exclamationmark.triangle"
        case .renamed, .converted, .restored: "checkmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .ready, .renamed, .converted, .restored: .green
        case .retry, .needsAccess: .orange
        case .failed: .red
        case .skipped: .secondary
        }
    }
}

struct FileTable: View {
    @Environment(\.appText) private var t
    @Bindable var model: WorkspaceModel
    @Binding var details: FileRow?
    let previewHost: PreviewHost

    private var reverse: Bool { model.phase == .undo }

    var body: some View {
        GeometryReader { geo in
            if geo.size.width > 590 {
                Table(model.rows, selection: $model.selected) {
                    TableColumn(reverse ? t("Aktueller Name") : t("Original")) { row in
                        HStack(spacing: 8) { thumbnail(row); source(row) }
                    }
                    TableColumn(reverse ? t("Ursprünglicher Name") : (model.converting ? t("Neue Kopie") : t("Neuer Name"))) { row in
                        target(row)
                    }
                    TableColumn(t("Status")) { row in
                        status(row)
                    }.width(166)
                }
                .tableStyle(.inset(alternatesRowBackgrounds: true))
            } else {
                List(model.rows, selection: $model.selected) { row in
                    HStack {
                        thumbnail(row)
                        VStack(alignment: .leading, spacing: 5) {
                            source(row)
                            HStack {
                                Image(systemName: "arrow.turn.down.right").foregroundStyle(.secondary)
                                target(row)
                            }
                        }
                        Spacer(minLength: 3)
                        status(row).frame(width: 166, alignment: .leading)
                    }
                    .padding(.vertical, 1)
                }
            }
        }
        .onDeleteCommand { model.remove(model.selected) }
        .contextMenu(forSelectionType: UUID.self) { ids in
            if let id = ids.first, ids.count == 1, let row = model.rows.first(where: { $0.id == id }) {
                Button(t("Details anzeigen")) { details = row }
            }
            if model.editing && !ids.isEmpty {
                Button(t("Aus Auswahl entfernen")) { model.remove(ids) }
            }
        } primaryAction: { ids in
            if let id = ids.first { details = model.rows.first { $0.id == id } }
        }
    }

    private func thumbnail(_ row: FileRow) -> some View {
        ThumbnailView(source: ImagePreviewSource(row, undoResult: reverse), host: previewHost)
            .frame(width: 32, height: 32)
            .background(.quaternary.opacity(0.5))
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .accessibilityHidden(true)
    }

    private func source(_ row: FileRow) -> some View {
        let name = reverse ? row.target ?? "—" : t.selection(row.item)
        return VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: name).lineLimit(1).truncationMode(.middle)
            if let folder = row.item.url?.deletingLastPathComponent() {
                Text(verbatim: folder.lastPathComponent).font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
            }
        }
        .help(row.item.url.map { $0.deletingLastPathComponent().appendingPathComponent(name).path } ?? name)
        .padding(.vertical, 3)
    }

    private func target(_ row: FileRow) -> some View {
        let name = reverse ? t.selection(row.item) : row.target ?? "—"
        return Text(verbatim: name)
            .monospacedDigit().lineLimit(1).truncationMode(.middle).help(name)
    }

    private func status(_ row: FileRow) -> some View {
        HStack(spacing: 5) {
            Image(systemName: row.state.symbol).foregroundStyle(row.state.color).accessibilityHidden(true)
            Text(t(row.state.label)).lineLimit(1)
            Spacer(minLength: 0)
            Button { details = row } label: {
                Image(systemName: "info.circle").frame(width: 24, height: 26)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(t("Details zu %@", t.selection(row.item)))
        }
        .help(row.state.reason.map(t.problem) ?? t(row.state.label))
    }
}

struct FileDetails: View {
    @Environment(\.appText) private var t
    let row: FileRow
    let reverse: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(t(row.state.label), systemImage: row.state.symbol).font(.title2.weight(.semibold))
            if let problem = row.state.reason {
                Text(row.state == .retry ? t("Der erste Vorschlag ist belegt. Prüfe den neuen Namen vor der Bestätigung.") : t.problem(problem))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text(t("Original")).foregroundStyle(.secondary)
                    Text(verbatim: t.selection(row.item))
                }
                if let target = row.target {
                    GridRow {
                        Text(reverse ? t("Umbenannt in") : t("Ziel")).foregroundStyle(.secondary)
                        Text(verbatim: target)
                    }
                }
                if let folder = row.item.url?.deletingLastPathComponent() {
                    GridRow {
                        Text(t("Ordner")).foregroundStyle(.secondary)
                        Text(verbatim: folder.path)
                    }
                }
            }
            .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            HStack { Spacer(); Button(t("Schließen")) { dismiss() }.keyboardShortcut(.defaultAction) }
        }
        .padding(24).frame(width: 440).onExitCommand { dismiss() }
    }
}
