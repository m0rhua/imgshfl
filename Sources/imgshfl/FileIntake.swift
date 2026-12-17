import AppKit
import UniformTypeIdentifiers
import imgshflCore

/// The panel starts its scope implicitly. Item providers may require an explicit start.
private final class AccessLease {
    let url: URL
    let releaseScope: Bool
    init(_ url: URL, panel: Bool) {
        self.url = url
        releaseScope = panel || url.startAccessingSecurityScopedResource()
    }
    deinit {
        if releaseScope { url.stopAccessingSecurityScopedResource() }
    }
}

@MainActor
final class AccessSession {
    private var grantedFolders: [URL: AccessLease] = [:]
    private var files: [UUID: AccessLease] = [:]

    func selection(_ url: URL, panel: Bool) -> Selection {
        let item = Selection(url)
        files[item.id] = AccessLease(url, panel: panel)
        return item
    }

    func retain(for inputs: [Selection], undo: UndoBatch) {
        let ids = Set(inputs.map(\.id))
        files = files.filter { ids.contains($0.key) }
        let folders = Set(inputs.compactMap { $0.url?.deletingLastPathComponent() }).union(undo.folders)
        grantedFolders = grantedFolders.filter { folders.contains($0.key) }
    }

    func choose(_ t: AppText) -> [Selection] {
        let panel = NSOpenPanel()
        panel.title = t("Bilder auswählen")
        panel.prompt = t("Hinzufügen")
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.resolvesAliases = false
        guard panel.runModal() == .OK else { return [] }
        return panel.urls.map { selection($0, panel: true) }
    }

    enum Grant { case granted, cancelled, wrongFolder }

    func grant(_ required: URL, _ t: AppText) -> Grant {
        let panel = NSOpenPanel()
        panel.title = t("Ordnerzugriff erlauben")
        panel.message = t("Wähle „%@“. imgshfl benötigt Zugriff für die ausgewählten Bilder und ihre Zielnamen. Der Zugriff endet spätestens beim Beenden.", required.lastPathComponent)
        panel.prompt = t("Ordner freigeben")
        panel.directoryURL = required
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = false
        panel.resolvesAliases = false
        guard panel.runModal() == .OK, let chosen = panel.url else { return .cancelled }
        let lease = AccessLease(chosen, panel: true)
        guard chosen.standardizedFileURL.path == required.standardizedFileURL.path else { return .wrongFolder }
        grantedFolders[required] = lease
        return .granted
    }
}
