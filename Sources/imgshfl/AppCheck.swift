#if APP_INTEGRATION_TEST
import AppKit
import SwiftUI
import imgshflCore
import ImageIO

struct LayoutMarker: NSViewRepresentable {
    let id: String
    func makeNSView(context: Context) -> NSView {
        let marker = NSView()
        marker.identifier = NSUserInterfaceItemIdentifier("layout." + id)
        return marker
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}

/// Compiled only into a separate test bundle. All input is generated in its own temporary directory.
@MainActor
enum AppCheck {
    struct Failure: Error { let message: String }

    static func run(_ model: WorkspaceModel) async {
        do {
            try await exercise(model)
            print("PASS: Sandbox, Drop, Schema, Vorschau, Umbenennen, Menü ⌘Z, Konflikt, Rücknahme, WebP-Export, Lizenzen, Sprachen")
            exit(EXIT_SUCCESS)
        } catch {
            print("FAIL: \(error)")
            exit(EXIT_FAILURE)
        }
    }

    private static func wait(_ label: String, until: () -> Bool) async throws {
        for _ in 0..<120 {
            if until() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw Failure(message: label)
    }

    // Deliver keys only to the test window. No global keyboard events or permissions.
    private static func verifyPlainKeys(_ model: WorkspaceModel) async throws {
        guard let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "main" }) else {
            throw Failure(message: "Main window unavailable")
        }
        let visible = Set(NSApp.windows.filter(\.isVisible).map(\.windowNumber))
        for (key, code) in [("s", UInt16(1)), ("h", 4), ("q", 12)] {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                guard let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false,
                    keyCode: code) else { throw Failure(message: "Missing key event") }
                window.sendEvent(event)
            }
            try await Task.sleep(for: .milliseconds(150))
            guard !model.showHelp, window.isVisible, window.attachedSheet == nil,
                  NSApp.windows.allSatisfy({ !$0.isVisible || !$0.canBecomeKey || visible.contains($0.windowNumber) }) else {
                throw Failure(message: "Unexpected command for plain key \(key)")
            }
        }
        print("Typing check passed")
    }

    private static func menuShortcut(_ key: String, keyCode: UInt16) throws {
        let modifiers = NSEvent.ModifierFlags.command
        let entries = NSApp.mainMenu?.items.compactMap(\.submenu) ?? []
        entries.forEach { menu in
            menu.delegate?.menuNeedsUpdate?(menu)
            menu.update()
        }
        let matches = entries.flatMap(\.items).filter { $0.keyEquivalent == key && $0.keyEquivalentModifierMask == modifiers }
        guard matches.count == 1, matches.first?.isEnabled == true,
              let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "main" }) else {
            throw Failure(message: "Shortcut \(key), entries: \(matches.map { $0.title }), active: \(matches.map { $0.isEnabled })")
        }
        // Ask this process's menu bar to resolve its own shortcut. No system events are posted.
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                                          timestamp: ProcessInfo.processInfo.systemUptime,
                                          windowNumber: window.windowNumber, context: nil,
                                          characters: key, charactersIgnoringModifiers: key,
                                          isARepeat: false, keyCode: keyCode),
              NSApp.mainMenu?.performKeyEquivalent(with: event) == true else {
            throw Failure(message: "Main menu did not handle ⌘\(key)")
        }
    }

    // A non-square fixture makes orientation, stretching and cropping visible.
    private static func landscape(_ index: Int) throws -> CGImage {
        guard let c = CGContext(data: nil, width: 640, height: 440, bitsPerComponent: 8,
                                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw Failure(message: "Fixture") }
        let palette = [[0x654e92, 0xffae6f, 0xb35e6c, 0x3e3858],
                       [0x689cbc, 0xf2eee3, 0x598d85, 0x22484e],
                       [0x286285, 0xf5c4a4, 0x48839c, 0x1e425c]][index]
        func color(_ i: Int) -> CGColor {
            let rgb = palette[i]
            return CGColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        }
        let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [color(0), color(1)] as CFArray, locations: nil)!
        c.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 440), end: CGPoint(x: 0, y: 120),
                             options: .drawsAfterEndLocation)
        c.setFillColor(CGColor(gray: 1, alpha: 0.9))
        c.fillEllipse(in: CGRect(x: 404 - index * 138, y: 218, width: 90, height: 90))
        c.setFillColor(color(2))
        c.fill(CGRect(x: 0, y: 0, width: 640, height: 162))
        c.setFillColor(color(3))
        c.fillEllipse(in: CGRect(x: -520 + index * 470, y: -230, width: 890, height: 380))
        guard let image = c.makeImage() else { throw Failure(message: "Drawing") }
        return image
    }

    private static func exercise(_ model: WorkspaceModel) async throws {
        guard Bundle.main.bundleIdentifier == "local.m0rhua.imgshfl.IntegrationTest" else {
            throw Failure(message: "Wrong bundle")
        }
        let fm = FileManager.default
        let parent = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: parent, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: parent) }
        let dir = parent.appendingPathComponent("Nordsee", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false)
        let source = dir.appendingPathComponent("Küste am Abend.pNg")
        let image = try landscape(0)
        guard let destination = CGImageDestinationCreateWithURL(source as CFURL, "public.png" as CFString, 1, nil)
        else { throw Failure(message: "Fixture") }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw Failure(message: "PNG") }
        let original = try Data(contentsOf: source)
        try await wait("Main window") { NSApp.windows.contains { $0.identifier?.rawValue == "main" } }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        try await Task.sleep(for: .milliseconds(500))
        NSApp.windows.first { $0.identifier?.rawValue == "main" }?.makeKeyAndOrderFront(nil)
        let initialChoice = model.showWelcome
        guard initialChoice else { throw Failure(message: "First launch missing") }
        try await wait("First launch language sheet") { NSApp.windows.contains(where: { $0.isSheet }) }
        model.setLanguage(.de)
        try await Task.sleep(for: .milliseconds(500))
        for (language, name) in [(InterfaceLanguage.de, "Umbenennen"), (.en, "Rename"), (.fr, "Renommer"), (.es, "Renombrar")] {
            model.setLanguage(language)
            guard !model.showWelcome, model.t("Umbenennen") == name,
                  model.t("%@ Bilder konvertieren", "23").contains("23"),
                  UserDefaults.standard.string(forKey: InterfaceLanguage.key) == language.rawValue else {
                throw Failure(message: "Translation \(language)")
            }
        }
        print("First launch: \(initialChoice)")
        model.save(NamingScheme())
        if CommandLine.arguments.contains("--layouts") { try await documentWindows(model) }
        model.setLanguage(.de)
        try await verifyPlainKeys(model)
        if CommandLine.arguments.contains("--layouts") { try await checkAbout() }
        guard model.drop([NSItemProvider(object: source as NSURL)]) else { throw Failure(message: "Drop") }
        try await wait("Drop preview") { !model.busy }
        guard model.canApply else { throw Failure(message: "Drop: \(model.rows.map(\.state))") }
        var config = NamingScheme()
        config.prefix = "urlaub"
        model.save(config)
        try await wait("Updated preview") { !model.busy }
        guard SettingsStore().load() == config, let target = model.rows.first?.target,
              model.exampleTarget == target, target.hasPrefix(config.stem), target.hasSuffix(".png"),
              try Data(contentsOf: source) == original else { throw Failure(message: "Updated target") }
        model.apply()
        model.apply() // A second activation must have no effect.
        try await wait("Move") { !model.busy }
        guard model.canUndo, model.counts.success == 1,
              try Data(contentsOf: dir.appendingPathComponent(target)) == original else {
            throw Failure(message: "Rename: \(model.rows.map(\.state))")
        }
        try await Task.sleep(for: .milliseconds(300))
        try menuShortcut("z", keyCode: 6)
        try await wait("Undo") { !model.busy && !model.canUndo }
        guard model.phase == .undo, model.counts.success == 1, try Data(contentsOf: source) == original,
              try fm.contentsOfDirectory(atPath: dir.path) == [source.lastPathComponent] else {
            throw Failure(message: "Original name or content")
        }

        let other = dir.appendingPathComponent("IMG_1234.PNG")
        guard let second = CGImageDestinationCreateWithURL(other as CFURL, "public.png" as CFString, 1, nil)
        else { throw Failure(message: "Second PNG fixture") }
        CGImageDestinationAddImage(second, try landscape(1), nil)
        guard CGImageDestinationFinalize(second) else { throw Failure(message: "Second PNG") }
        let otherBytes = try Data(contentsOf: other)
        guard model.drop([source, other].map { NSItemProvider(object: $0 as NSURL) }) else {
            throw Failure(message: "Second drop")
        }
        try await wait("Two files") { !model.busy }
        guard model.counts.ready == 2, let blockedName = model.rows.first?.target else {
            throw Failure(message: "Two ready rows")
        }
        try await renderWindow("preview", appearance: .darkAqua)
        if CommandLine.arguments.contains("--layouts") { try await checkHover(model, appearance: .darkAqua) }
        let blocked = dir.appendingPathComponent(blockedName)
        let outsideData = Data("Belegt".utf8)
        try outsideData.write(to: blocked, options: .withoutOverwriting)
        model.apply()
        try await wait("Partial success") { !model.busy }
        guard model.undo.count == 1, model.counts.ready == 1 else { throw Failure(message: "Late conflict") }
        config.prefix = "NEU"
        model.save(config)
        try await wait("Retry preview") { !model.busy }
        guard model.counts.success == 1, model.rows.first?.target?.hasPrefix(config.stem) == true else {
            throw Failure(message: "Partial batch after settings change")
        }
        model.apply()
        try await wait("Retry") { !model.busy }
        guard model.undo.count == 2, model.counts.success == 2 else { throw Failure(message: "Combined undo") }
        model.requestUndo()
        try await wait("Second undo") { !model.busy }
        guard model.counts.success == 2, try Data(contentsOf: blocked) == outsideData,
              try Data(contentsOf: other) == otherBytes, try Data(contentsOf: source) == original else {
            throw Failure(message: "Restored files after collision")
        }
        let photo = dir.appendingPathComponent("Leuchtturm.JpEG")
        guard let jpg = CGImageDestinationCreateWithURL(photo as CFURL, "public.jpeg" as CFString, 1, nil)
        else { throw Failure(message: "JPEG fixture") }
        CGImageDestinationAddImage(jpg, try landscape(2), nil)
        guard CGImageDestinationFinalize(jpg) else { throw Failure(message: "JPEG data") }
        let jpeg = try Data(contentsOf: photo)
        guard model.drop([photo, source, other].map { NSItemProvider(object: $0 as NSURL) }) else {
            throw Failure(message: "Conversion drop")
        }
        try await wait("Import photos") { !model.busy }
        model.configure(converting: true, options: Conversion())
        try await wait("Conversion preview") { !model.busy }
        guard model.counts.ready == 3, model.exampleTarget == "Leuchtturm.webp" else {
            throw Failure(message: "WebP preview")
        }
        try await renderWindow("export", appearance: .aqua)
        if CommandLine.arguments.contains("--layouts") {
            for language in [InterfaceLanguage.en, .fr, .es] {
                model.setLanguage(language)
                try await renderWindow("export-\(language.rawValue)", appearance: .darkAqua)
            }
            model.setLanguage(.de)
            try await checkLayout(model)
        }
        model.apply()
        try await wait("Convert") { !model.busy }
        let webp = dir.appendingPathComponent("Leuchtturm.webp")
        guard model.counts.success == 3, !model.canUndo, try Data(contentsOf: photo) == jpeg,
              try Data(contentsOf: other) == otherBytes,
              let decoded = CGImageSourceCreateWithURL(webp as CFURL, nil),
              CGImageSourceGetType(decoded) as String? == "org.webmproject.webp",
              CGImageSourceCreateImageAtIndex(decoded, 0, nil) != nil else {
            throw Failure(message: "WebP file or original")
        }
        model.configure(converting: true, options: Conversion(format: .png, useScheme: true))
        try await wait("New format") { !model.busy }
        guard model.counts.ready == 1, model.rows.first?.target?.hasPrefix(config.stem) == true else {
            throw Failure(message: "New format preview")
        }
        guard let license = Bundle.main.url(forResource: "Licenses", withExtension: "txt") else {
            throw Failure(message: "Licenses")
        }
        let notices = try String(contentsOf: license, encoding: .utf8)
        guard ["m0rhua", "Google Inc.", "Additional IP Rights Grant (Patents)", "Sean Barrett", "Mark Adler"]
            .allSatisfy(notices.contains)
        else { throw Failure(message: "Missing attribution") }
    }

    private static func checkLayout(_ model: WorkspaceModel) async throws {
        guard let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "main" }),
              let content = window.contentView else { throw Failure(message: "Main window") }
        let original = window.frame
        defer { window.setFrame(original, display: true) }

        func markers(_ view: NSView) -> [NSView] {
            var result = view.identifier?.rawValue.hasPrefix("layout.") == true ? [view] : []
            for child in view.subviews { result.append(contentsOf: markers(child)) }
            return result
        }
        let formats: [OutputFormat?] = [nil, .webp, .jpeg, .png, .tiff, .bmp, .tga]
        for width in [752, 506] {
            var frame = original
            frame.size.width = CGFloat(width)
            window.setFrame(frame, display: true)
            try await Task.sleep(for: .milliseconds(200))
            let baseline = window.frame
            var areas = [String: CGRect]()
            for language in [InterfaceLanguage.de, .en, .fr, .es] {
                model.setLanguage(language)
                for target in formats {
                    let settings = Conversion(format: target ?? .webp, useScheme: target == .png,
                                              quality: target == .webp ? .lossless : .balanced)
                    model.configure(converting: target != nil, options: settings)
                    try await wait("Refresh") { !model.busy }
                    try await Task.sleep(for: .milliseconds(90))
                    content.layoutSubtreeIfNeeded()
                    guard window.frame == baseline else { throw Failure(message: "Window changed at \(width)") }
                    let spots = markers(content)
                    let expected = target == nil ? ["mode", "table"] : ["mode", "table", "format", "name"]
                    for key in expected {
                        guard let marker = spots.first(where: { $0.identifier?.rawValue == "layout." + key })
                        else { throw Failure(message: "No frame for \(key)") }
                        let rect = marker.convert(marker.bounds, to: content)
                        guard rect.width > 0, rect.height > 0, content.bounds.insetBy(dx: -1, dy: -1).contains(rect) else {
                            throw Failure(message: "Outside window: \(key) \(rect)")
                        }
                        if let previous = areas[key] {
                            guard abs(previous.minX - rect.minX) <= 1, abs(previous.minY - rect.minY) <= 1,
                                  abs(previous.width - rect.width) <= 1, abs(previous.height - rect.height) <= 1 else {
                                throw Failure(message: "\(language) \(width) \(target?.label ?? "Rename") \(key) \(previous) -> \(rect)")
                            }
                        } else { areas[key] = rect }
                    }
                }
            }
            print("Layout check \(Int(baseline.width)) pt · 28 combinations · \(areas)")
            if width == 506 {
                try await renderWindow("compact", appearance: .aqua)
                try await checkHover(model, appearance: .aqua)
            }
        }
        model.setLanguage(.de)
        model.configure(converting: true, options: Conversion())
        try await wait("Reset format") { !model.busy }
    }

    // Capture the English documentation before any test images are selected.
    private static func documentWindows(_ model: WorkspaceModel) async throws {
        guard model.rows.isEmpty, let main = NSApp.windows.first(where: { $0.identifier?.rawValue == "main" })
        else { throw Failure(message: "Expected an empty workspace") }
        model.setLanguage(.en)
        try menuShortcut(",", keyCode: 43)
        try await wait("Settings panel") { NSApp.keyWindow != nil && NSApp.keyWindow !== main }
        guard let settings = NSApp.keyWindow else { throw Failure(message: "Settings") }
        settings.makeFirstResponder(nil)
        try await renderWindow("settings", appearance: .aqua, panel: settings)
        settings.close()
        main.makeKeyAndOrderFront(nil)
        try await renderWindow("start", appearance: .aqua)
        model.configure(converting: true, options: Conversion())
        try await renderWindow("convert-empty", appearance: .darkAqua)
        model.configure(converting: false, options: Conversion())
    }

    private static func checkAbout() async throws {
        guard let main = NSApp.windows.first(where: { $0.identifier?.rawValue == "main" }),
              Bundle.main.image(forResource: "AboutLogo-Light") != nil,
              Bundle.main.image(forResource: "AboutLogo-Dark") != nil else {
            throw Failure(message: "About resources")
        }
        AboutPanel.show()
        try await wait("About panel") { NSApp.keyWindow != nil && NSApp.keyWindow !== main }
        guard let panel = NSApp.keyWindow else { throw Failure(message: "About") }
        try await renderWindow("about-light", appearance: .aqua, panel: panel)
        try await renderWindow("about-dark", appearance: .darkAqua, panel: panel)
        panel.close()
        main.makeKeyAndOrderFront(nil)
    }

    private static func checkHover(_ model: WorkspaceModel, appearance: NSAppearance.Name) async throws {
        func find<T: NSView>(_ type: T.Type, in root: NSView) -> T? {
            if let view = root as? T, !view.visibleRect.isEmpty { return view }
            for child in root.subviews {
                if let match = find(type, in: child) { return match }
            }
            return nil
        }
        guard let main = NSApp.windows.first(where: { $0.identifier?.rawValue == "main" }),
              let content = main.contentView, let host = find(PreviewHost.self, in: content),
              let thumb = find(ThumbnailImageView.self, in: content), thumb.source != nil,
              thumb.trackingAreas.contains(where: { $0.options.contains(.mouseEnteredAndExited) })
        else { throw Failure(message: "Preview host or thumbnail") }
        func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.enterExitEvent(with: type, location: thumb.convert(.zero, to: nil), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: main.windowNumber,
                context: nil, eventNumber: 1, trackingNumber: 0, userData: nil)!
        }
        let frame = thumb.convert(thumb.bounds, to: content)
        guard frame.size == CGSize(width: 32, height: 32) else {
            throw Failure(message: "Thumbnail size \(frame)")
        }
        let selection = model.selected
        thumb.mouseEntered(with: event(.mouseEntered))
        thumb.mouseExited(with: event(.mouseExited))
        try await Task.sleep(for: .milliseconds(260))
        guard host.subviews.isEmpty else { throw Failure(message: "Transient hover") }
        thumb.mouseEntered(with: event(.mouseEntered))
        try await wait("Enlarged preview") { host.subviews.count == 1 }
        try await renderWindow(appearance == .aqua ? "hover-compact" : "hover-wide", appearance: appearance)
        guard let card = host.subviews.first, host.bounds.insetBy(dx: -1, dy: -1).contains(card.frame),
              !card.frame.intersects(thumb.convert(thumb.bounds, to: host)), card.frame.width > 100,
              frame == thumb.convert(thumb.bounds, to: content), model.selected == selection else {
            throw Failure(message: "Preview layout or selection")
        }
        thumb.mouseExited(with: event(.mouseExited))
        guard host.subviews.isEmpty else { throw Failure(message: "Preview not dismissed") }
        print("Hover check \(Int(main.frame.width)) pt")
    }

    private static func renderWindow(_ name: String, appearance: NSAppearance.Name, panel: NSWindow? = nil) async throws {
        guard CommandLine.arguments.contains("--layouts") else { return }
        guard let window = panel ?? NSApp.windows.first(where: { $0.identifier?.rawValue == "main" }),
              let view = window.contentView?.superview else { throw Failure(message: "No content view") }
        if NSApp.appearance?.name != appearance { NSApp.appearance = NSAppearance(named: appearance) }
        if window.appearance?.name != appearance { window.appearance = NSAppearance(named: appearance) }
        // Changing focus dismisses the hover card. Never reactivate an already focused window.
        for _ in 0..<4 {
            if !window.isKeyWindow {
                NSApp.activate()
                window.makeKeyAndOrderFront(nil)
            }
            try await Task.sleep(for: .milliseconds(300))
            if window.isKeyWindow { break }
        }
        guard window.isKeyWindow else { throw Failure(message: "Window lost focus: \(name)") }
        view.layoutSubtreeIfNeeded()
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            throw Failure(message: "Window capture failed")
        }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-\(UUID()).png")
        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            throw Failure(message: "Window image missing")
        }
        try data.write(to: file, options: .withoutOverwriting)
        print("Layout \(file.path)")
    }
}
#endif
