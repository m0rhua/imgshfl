import AppKit
import Observation
import imgshflCore

@MainActor @Observable
final class WorkspaceModel {
    enum Phase { case preview, result, undo }
    enum Activity: String {
        case drop = "Dateien werden übernommen"
        case inspect = "Bilder werden geprüft"
        case apply = "Bilder werden umbenannt"
        case convert = "Bilder werden konvertiert"
        case reverse = "Namen werden wiederhergestellt"
    }

    private let store = SettingsStore()
    private(set) var language: InterfaceLanguage
    private(set) var showWelcome: Bool
    var t: AppText { AppText(language) }
    @ObservationIgnored private let access = AccessSession()
    @ObservationIgnored private var currentTask: Task<[FileRow], Never>?
    @ObservationIgnored private var operation = UUID()
    private(set) var rows: [FileRow] = []
    private(set) var exampleTarget: String?
    private(set) var scheme: NamingScheme
    private(set) var phase: Phase = .preview
    private(set) var activity: Activity?
    private(set) var counts = Counts()
    private(set) var undo = UndoBatch()
    private(set) var progress = 0.0
    private(set) var stopping = false
    private(set) var folderRequests: [URL] = []
    private(set) var converting = false
    private(set) var options = Conversion()
    private var conversion: Conversion? { converting ? options : nil }
    var selected = Set<UUID>()
    var mainWindowActive = true
    var showHelp = false
    var notice: String?
    var showUndoQuestion = false

    init() {
        #if APP_INTEGRATION_TEST
        if Bundle.main.bundleIdentifier == "local.m0rhua.imgshfl.IntegrationTest" {
            UserDefaults.standard.removeObject(forKey: InterfaceLanguage.key)
        }
        #endif
        let saved = UserDefaults.standard.string(forKey: InterfaceLanguage.key).flatMap(InterfaceLanguage.init)
        language = saved ?? .system
        showWelcome = saved == nil
        scheme = store.load()
    }

    func setLanguage(_ choice: InterfaceLanguage) {
        UserDefaults.standard.set(choice.rawValue, forKey: InterfaceLanguage.key)
        language = choice
        showWelcome = false
    }

    var busy: Bool { activity != nil }
    var writing: Bool { activity == .apply || activity == .convert || activity == .reverse }
    var canApply: Bool { !busy && counts.ready > 0 && phase != .undo }
    var canUndo: Bool { !busy && !converting && undo.count > 0 }
    var editing: Bool { phase == .preview && !rows.isEmpty }

    func configure(converting newMode: Bool, options newOptions: Conversion) {
        guard !busy, newMode != converting || newOptions != options else { return }
        let wasConverting = converting
        let sameNames = newMode == converting && options.format == newOptions.format
            && options.useScheme == newOptions.useScheme
        converting = newMode
        options = newOptions
        if options.format != .webp, options.quality == .lossless { options.quality = .balanced }
        if editing || (phase == .result && wasConverting) {
            // Conversion leaves the selected sources in place, so they can be exported again.
            let previous = sameNames ? rows : []
            inspect(rows.map(\.item), keeping: previous)
        } else if phase != .preview { clear() }
    }

    func choose() {
        guard !busy else { return }
        let items = access.choose(t)
        if !items.isEmpty { add(items) }
    }

    func drop(_ providers: [NSItemProvider]) -> Bool {
        guard !showWelcome, !busy, !providers.isEmpty else { return false }
        let token = UUID()
        operation = token
        activity = .drop
        _ = DropReceiver(providers: providers) { [weak self] items in
            guard let self, self.operation == token else { return }
            self.activity = nil
            let selection = items.map { item in
                if let url = item.url { return self.access.selection(url, panel: false) }
                return item
            }
            self.add(selection)
        }
        return true
    }

    func clear() {
        guard !busy else { return }
        replace([], phase: .preview)
    }

    func remove(_ ids: Set<UUID>) {
        guard editing, !busy, !ids.isEmpty else { return }
        let remaining = rows.filter { !ids.contains($0.id) }
        if remaining.isEmpty { clear() }
        else { inspect(remaining.map(\.item), keeping: remaining) }
    }

    func save(_ newValue: NamingScheme) {
        guard !busy, store.save(newValue), scheme != newValue else { return }
        scheme = newValue
        if converting && !options.useScheme { return }
        exampleTarget = nil
        if editing { inspect(rows.map(\.item)) }
        else if phase == .result { refreshPending(keepingNames: false) }
    }

    func grant(_ folder: URL) {
        guard !busy else { return }
        switch access.grant(folder, t) {
        case .cancelled: break
        case .wrongFolder: notice = t("Wähle genau diesen Ordner im Dialog.\n%@", folder.path)
        case .granted:
            if phase == .undo {
                notice = t("Ordner freigegeben. Du kannst die Rücknahme jetzt erneut starten.")
            } else if phase == .result {
                refreshPending(keepingNames: true)
            } else {
                inspect(rows.map(\.item), keeping: rows)
            }
        }
    }

    func apply() {
        guard canApply else { return }
        let plan = rows
        let config = scheme
        let continuing = phase == .result && counts.success > 0
        let copies = converting
        start(copies ? .convert : .apply) { progress in
            if copies { return RenameEngine.convert(plan, scheme: config, progress: progress) }
            return RenameEngine.rename(plan, scheme: config, progress: progress)
        } finish: { [self] output in
            if !copies { undo.record(output, continuingBatch: continuing) }
            replace(output, phase: .result)
        }
    }

    func requestUndo() {
        guard canUndo else { return }
        if editing { showUndoQuestion = true }
        else { restore() }
    }

    func restore() {
        guard canUndo else { return }
        let batch = undo
        start(.reverse) { progress in
            RenameEngine.undo(batch, progress: progress)
        } finish: { [self] output in
            undo.removeRestored(output)
            replace(output, phase: .undo)
        }
    }

    func cancel() {
        if writing {
            stopping = true
            currentTask?.cancel()
        } else if activity == .drop {
            operation = UUID()
            activity = nil
        } else if activity == .inspect {
            currentTask?.cancel()
        }
    }

    private func add(_ items: [Selection]) {
        let old = editing ? rows : []
        inspect(old.map(\.item) + items, keeping: old)
    }

    // Keep successful rows and their undo records when only part of the batch needs a new preview.
    private func refreshPending(keepingNames: Bool) {
        let pending = rows.filter { $0.isReady || $0.state == .needsAccess }
        guard !pending.isEmpty else { return }
        let config = scheme
        let mode = conversion
        start(.inspect) { progress in
            await RenamePlanner.preview(pending.map(\.item), scheme: config,
                                         keeping: keepingNames ? pending : [], converting: mode, progress: progress)
        } finish: { [self] output in
            let updates = Dictionary(uniqueKeysWithValues: output.map { ($0.id, $0) })
            replace(rows.map { updates[$0.id] ?? $0 }, phase: .result)
        }
    }

    private func inspect(_ inputs: [Selection], keeping previous: [FileRow] = []) {
        let config = scheme
        let mode = conversion
        start(.inspect) { progress in
            await RenamePlanner.preview(inputs, scheme: config, keeping: previous, converting: mode, progress: progress)
        } finish: { [self] output in
            replace(output, phase: .preview)
        }
    }

    private func replace(_ output: [FileRow], phase: Phase) {
        rows = output
        counts = Counts(output)
        // Show an actual proposed file name, including its extension, alongside the current scheme.
        let sample = output.first { $0.isReady } ?? output.first { $0.target != nil && $0.state == .needsAccess }
        let previous = exampleTarget
        exampleTarget = phase == .undo ? nil : sample?.target
        if phase == .result, exampleTarget == nil, let previous,
           output.contains(where: { $0.target == previous && ($0.state == .renamed || $0.state == .converted) }) {
            exampleTarget = previous
        }
        self.phase = phase
        selected = []
        let needed = output.filter { $0.state == .needsAccess }.compactMap { $0.item.url?.deletingLastPathComponent() }
        folderRequests = Array(Set(needed)).sorted { $0.path < $1.path }
        // Result rows still need read access for their previews, including after undo.
        access.retain(for: output.map(\.item), undo: undo)
    }

    private func start(_ job: Activity,
                       work: @escaping @Sendable (@escaping ProgressHandler) async -> [FileRow],
                       finish: @escaping @MainActor ([FileRow]) -> Void) {
        guard !busy else { return }
        let token = UUID()
        operation = token
        progress = 0
        stopping = false
        activity = job
        let report: ProgressHandler = { [weak self] n, total in
            Task { @MainActor in
                guard let self, self.operation == token, self.activity == job else { return }
                self.progress = max(self.progress, Double(n) / Double(max(1, total)))
            }
        }
        let task = Task.detached(priority: .userInitiated) { await work(report) }
        currentTask = task
        Task {
            let output = await task.value
            guard operation == token else { return }
            currentTask = nil
            activity = nil
            stopping = false
            if job == .inspect && task.isCancelled { clear() }
            else { finish(output) }
        }
    }

    func allowQuit() -> Bool {
        if writing {
            let alert = NSAlert()
            alert.messageText = t("imgshfl arbeitet noch")
            alert.informativeText = t("Warte bis zum Abschluss oder stoppe nach der aktuellen Datei.")
            alert.addButton(withTitle: t("Weiterarbeiten"))
            alert.addButton(withTitle: t("Vorgang stoppen"))
            if alert.runModal() == .alertSecondButtonReturn { cancel() }
            return false
        }
        guard undo.count > 0 else { return true }
        let alert = NSAlert()
        alert.messageText = t("imgshfl beenden?")
        alert.informativeText = t("Die neuen Dateinamen bleiben erhalten. Nach dem Beenden lässt sich der letzte Vorgang nicht mehr rückgängig machen.")
        alert.addButton(withTitle: t("Abbrechen"))
        alert.addButton(withTitle: t("Beenden"))
        return alert.runModal() == .alertSecondButtonReturn
    }
}
