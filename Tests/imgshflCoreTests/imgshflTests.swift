import Testing
import Foundation
import CryptoKit
import Darwin
import ImageIO
import UniformTypeIdentifiers
@testable import imgshflCore

private extension FileInspector {
    func inspect(_ url: URL) throws -> Fingerprint {
        switch inspect(url, converting: nil) {
        case .success(let fingerprint): return fingerprint
        case .failure(let issue, _): throw issue
        }
    }
}

final class Fixture {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("imgshfl-Tests-\(UUID().uuidString)", isDirectory: true)
    let manager = FileManager.default

    init() throws {
        try manager.createDirectory(at: dir, withIntermediateDirectories: false)
    }

    deinit { try? manager.removeItem(at: dir) }

    func image(_ name: String, _ type: UTType = .png) throws -> URL {
        let path = dir.appendingPathComponent(name)
        let ctx = try #require(CGContext(data: nil, width: 48, height: 48, bitsPerComponent: 8,
                                         bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        ctx.setFillColor(red: 0.1, green: 0.4, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: 48, height: 48))
        let image = try #require(ctx.makeImage())
        let destination = try #require(CGImageDestinationCreateWithURL(path as CFURL, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        try #require(CGImageDestinationFinalize(destination))
        return path
    }

    func digest(_ url: URL) throws -> SHA256.Digest {
        SHA256.hash(data: try Data(contentsOf: url))
    }

    func plan(_ urls: [URL]) async -> [FileRow] {
        await RenamePlanner.preview(urls.map { Selection($0) }, scheme: NamingScheme())
    }
}

@Test func defaultsAreValid() {
    let scheme = NamingScheme()
    #expect(scheme.example() == "imgshfl_k8m2x9q4.jpg")
    for format in OutputFormat.allCases {
        #expect(scheme.example(for: format) == "imgshfl_k8m2x9q4." + format.rawValue)
    }
    #expect(scheme.alphabet.count == 36)
    #expect(scheme.validationError == nil)
}

@Test(arguments: 1...7) func alphabets(mask: Int) throws {
    var scheme = NamingScheme()
    scheme.lowercase = mask & 1 != 0
    scheme.uppercase = mask & 2 != 0
    scheme.digits = mask & 4 != 0
    scheme.prefix = ""
    var rng = SystemRandomNumberGenerator()
    for length in [4, 8, 32] {
        scheme.length = length
        let generator = try #require(NameGenerator(scheme))
        let name = generator.name(extension: "JpG", using: &rng)
        #expect(name.hasSuffix(".jpg"))
        #expect(name.count == length + 4)
        #expect(name.utf8.prefix(length).allSatisfy { scheme.alphabet.contains($0) })
    }
}

@Test func invalidNamesAndSeparators() {
    var value = NamingScheme()
    for prefix in [".hide", "../", "a/b", "foo:bar", "\u{0}", "a\nb", "\u{202e}", String(repeating: "ü", count: 160)] {
        value.prefix = prefix
        #expect(value.validationError != nil)
        #expect(NameGenerator(value) == nil)
    }
    value.prefix = "   "
    #expect(value.stem == "")
    value.prefix = "März_"
    #expect(value.stem == "März_")
    value.prefix = "März"
    value.separator = .hyphen
    #expect(value.stem == "März-")
    value.separator = .none
    #expect(value.stem == "März")
    for n in [3, 33] {
        value.length = n
        #expect(NameGenerator(value) == nil)
    }
    value.length = 4
    value.lowercase = false
    value.digits = false
    #expect(NameGenerator(value) == nil)
}

@Test func prefixReservesSpaceForEveryExtension() throws {
    var scheme = NamingScheme()
    scheme.prefix = String(repeating: "a", count: 241)
    let generator = try #require(NameGenerator(scheme))
    var rng = SystemRandomNumberGenerator()
    for ext in ImagePolicy.supportedExtensions.union(OutputFormat.allCases.map(\.rawValue)) {
        #expect(generator.name(extension: ext, using: &rng).utf8.count <= 255)
    }
    scheme.prefix += "b"
    #expect(scheme.validationError != nil)
    scheme.prefix = ".\u{0301}hidden"
    #expect(scheme.validationError != nil)
}

@Test func settingsRoundTrip() throws {
    let key = "test.imgshfl.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: key))
    defer { defaults.removePersistentDomain(forName: key) }
    let store = SettingsStore(defaults: defaults)
    var value = store.load()
    #expect(value == NamingScheme())
    value.prefix = "Küste 🦀"
    value.length = 21
    value.uppercase = true
    #expect(store.save(value))
    #expect(SettingsStore(defaults: defaults).load() == value)
    value.length = 999
    #expect(!store.save(value))
    #expect(store.load().length == 21)
    #expect(store.save(NamingScheme()))
    #expect(store.load() == NamingScheme())
}

@Test func singleRoundTrip() async throws {
    let f = try Fixture()
    let url = try f.image("Grüße & 100% #1.JpG", .jpeg)
    let digest = try f.digest(url)
    let plan = await f.plan([url])
    try #require(plan[0].state == .ready)
    let target = try #require(plan[0].target)
    #expect(target.hasSuffix(".jpg"))
    let renamed = f.dir.appendingPathComponent(target)
    #expect(!f.manager.fileExists(atPath: renamed.path))
    let results = RenameEngine.rename(plan, scheme: NamingScheme())
    try #require(results[0].state == .renamed)
    #expect(try f.digest(renamed) == digest)
    #expect(!f.manager.fileExists(atPath: url.path))
    #expect(try FileInspector().inspect(renamed) == plan[0].fingerprint)
    var undo = UndoBatch()
    undo.record(results, continuingBatch: false)
    let restored = RenameEngine.undo(undo)
    #expect(restored[0].state == .restored)
    #expect(try f.digest(url) == digest)
    undo.removeRestored(restored)
    #expect(undo.count == 0)
}

@Test func formatsAndDuplicates() async throws {
    let f = try Fixture()
    let other = try Fixture()
    let images = try [f.image("1.png"), f.image("2.JPEG", .jpeg), f.image("3.tif", .tiff),
                      f.image("4.GIF", .gif), f.image("5.bmp", .bmp), other.image("1.png")]
    let hard = f.dir.appendingPathComponent("Hard.png")
    try f.manager.linkItem(at: images[0], to: hard)
    let link = f.dir.appendingPathComponent("Link.png")
    try f.manager.createSymbolicLink(at: link, withDestinationURL: images[0])
    let fake = f.dir.appendingPathComponent("falsch.jpg")
    try Data("Kein Bild".utf8).write(to: fake)
    let disguised = try f.image("Fake.jpeg")
    let text = try f.image("Bild.txt")
    let missing = f.dir.appendingPathComponent("missing.png")
    let inputs = images + [images[0], hard, link, fake, disguised, text, missing, f.dir]
    let rows = await f.plan(inputs)
    #expect(rows.map(\.state) == Array(repeating: .ready, count: images.count) +
            [.skipped(.duplicate), .skipped(.duplicate), .skipped(.notRegular), .skipped(.mismatch),
             .skipped(.mismatch), .skipped(.unsupported), .failed(.unavailable), .skipped(.notRegular)])
    let result = Counts(RenameEngine.rename(rows, scheme: NamingScheme()))
    #expect(result.success == images.count)
    #expect(result.failed == 1)
    #expect(result.skipped == 7)
}

@Test func lateCollisionAndPartialUndo() async throws {
    let f = try Fixture()
    let first = try f.image("A.png")
    let second = try f.image("B.png")
    let rows = await f.plan([first, second])
    let target = f.dir.appendingPathComponent(try #require(rows[0].target))
    let occupied = Data("Belegt".utf8)
    try occupied.write(to: target)
    let result = RenameEngine.rename(rows, scheme: NamingScheme())
    #expect(result.map(\.state) == [.retry, .renamed])
    #expect(result[0].target != rows[0].target)
    #expect(try Data(contentsOf: target) == occupied)
    #expect(f.manager.fileExists(atPath: first.path))
    var undo = UndoBatch()
    undo.record(result, continuingBatch: false)
    let retry = RenameEngine.rename(result, scheme: NamingScheme())
    undo.record(retry, continuingBatch: true)
    #expect(undo.count == 2)
    try occupied.write(to: second)
    let restored = RenameEngine.undo(undo)
    #expect(restored.map(\.state) == [.restored, .skipped(.taken)])
    undo.removeRestored(restored)
    #expect(undo.count == 1)
    #expect(try Data(contentsOf: second) == occupied)
    #expect(f.manager.fileExists(atPath: first.path))
}

@Test func sourceReplacedAndDeleted() async throws {
    let f = try Fixture()
    let a = try f.image("a.png")
    let b = try f.image("b.png")
    let c = try f.image("c.png")
    let rows = await f.plan([a, b, c])
    try Data("replacement".utf8).write(to: a, options: .atomic)
    try f.manager.removeItem(at: b)
    let result = RenameEngine.rename(rows, scheme: NamingScheme())
    #expect(result.map(\.state) == [.skipped(.changed), .failed(.unavailable), .renamed])
    #expect(try Data(contentsOf: a) == Data("replacement".utf8))
    var undo = UndoBatch()
    undo.record(result, continuingBatch: false)
    let changed = f.dir.appendingPathComponent(try #require(result[2].target))
    try Data("replacement".utf8).write(to: changed, options: .atomic)
    #expect(RenameEngine.undo(undo)[0].state == .skipped(.changed))
}

@Test func accessDenied() async throws {
    let f = try Fixture()
    let file = try f.image("locked.png")
    let rows = await f.plan([file])
    try #require(chmod(f.dir.path, 0o500) == 0)
    defer { chmod(f.dir.path, 0o700) }
    #expect(RenameEngine.rename(rows, scheme: NamingScheme())[0].state == .needsAccess)
    #expect(f.manager.fileExists(atPath: file.path))
}

@Test func exclusiveEvenAfterLookup() throws {
    let f = try Fixture()
    let image = try f.image("original.png")
    let folder = try Directory(f.dir)
    let fingerprint = try FileInspector().inspect(image)
    let name = "Ziel.png"
    #expect(try folder.lookup(name) == nil)
    let second = Process()
    second.executableURL = URL(fileURLWithPath: "/usr/bin/touch")
    second.arguments = [f.dir.appendingPathComponent(name).path]
    try second.run()
    second.waitUntilExit()
    #expect(second.terminationStatus == 0)
    #expect(throws: FileIssue.taken) {
        try ExclusiveRenamer.move(in: folder, from: image.lastPathComponent, to: name, expected: fingerprint)
    }
    #expect(try folder.fingerprint(name).bytes == 0)
    #expect(try folder.fingerprint(image.lastPathComponent) == fingerprint)
}

private struct Repeatable: RandomNumberGenerator {
    mutating func next() -> UInt64 { UInt64.max }
}

@Test func reservedAndDanglingLinks() throws {
    let f = try Fixture()
    let img = try f.image("a.png")
    let next = try f.image("b.png")
    var scheme = NamingScheme()
    scheme.lowercase = false
    scheme.length = 4
    var allocator = NameAllocator(scheme)
    var fixed = Repeatable()
    let first = try allocator.plan(Selection(img), FileInspector().inspect(img), using: &fixed)
    let target = try #require(first.target)
    #expect(target == "imgshfl_9999.png")
    let second = try allocator.plan(Selection(next), FileInspector().inspect(next), using: &fixed)
    #expect(second.state == .skipped(.exhausted))
    try f.manager.createSymbolicLink(at: f.dir.appendingPathComponent(target),
                                     withDestinationURL: f.dir.appendingPathComponent("missing"))
    var fresh = NameAllocator(scheme)
    let result = try fresh.plan(Selection(img), FileInspector().inspect(img), using: &fixed)
    #expect(result.state == .skipped(.exhausted))
    #expect(try #require(NameGenerator(scheme)).capacity(caseSensitive: false) == 10_000)
}

@Test func newFilesKeepPreview() async throws {
    let f = try Fixture()
    let first = Selection(try f.image("a.png"))
    let second = Selection(try f.image("b.png"))
    let rows = await RenamePlanner.preview([first], scheme: NamingScheme())
    let more = await RenamePlanner.preview([first, second], scheme: NamingScheme(), keeping: rows)
    #expect(more[0].target == rows[0].target)
    #expect(more[1].target != rows[0].target)
    #expect(try f.manager.contentsOfDirectory(atPath: f.dir.path).count == 2)
}

@Test func refreshWithDifferentSchemeDiscardsPreviousNames() async throws {
    let f = try Fixture()
    let item = Selection(try f.image("Bild.pNg"))
    let prior = await RenamePlanner.preview([item], scheme: NamingScheme())
    var scheme = NamingScheme()
    scheme.prefix = "reisen"
    let rows = await RenamePlanner.preview([item], scheme: scheme, keeping: prior)
    #expect(rows.first?.target?.hasPrefix(scheme.stem) == true)
    #expect(rows.first?.target != prior.first?.target)
}

@Test func replacedParentEvenWithSameSourceIsRejected() async throws {
    let f = try Fixture()
    let folder = f.dir.appendingPathComponent("Auswahl", isDirectory: true)
    let moved = f.dir.appendingPathComponent("Verschoben", isDirectory: true)
    try f.manager.createDirectory(at: folder, withIntermediateDirectories: false)
    let original = try f.image("Auswahl/Probe.pNg")
    let before = try f.digest(original)
    let rows = await f.plan([original])
    let copies = await RenamePlanner.preview([Selection(original)], scheme: NamingScheme(), converting: Conversion())
    try #require(rows[0].isReady && copies[0].isReady)
    try f.manager.moveItem(at: folder, to: moved)
    try f.manager.createDirectory(at: folder, withIntermediateDirectories: false)
    try f.manager.linkItem(at: moved.appendingPathComponent(original.lastPathComponent), to: original)
    #expect(RenameEngine.rename(rows, scheme: NamingScheme())[0].state == .skipped(.changed))
    #expect(RenameEngine.convert(copies, scheme: NamingScheme())[0].state == .skipped(.changed))
    #expect(try f.digest(original) == before)
    #expect(try f.manager.contentsOfDirectory(atPath: folder.path) == [original.lastPathComponent])
}

@Test func previewsFollowMovesAndRejectReplacedImages() async throws {
    let f = try Fixture()
    let file = try f.image("Quelle.pNg")
    let replacement = try f.image("Ersatz.png")
    let rows = await f.plan([file, f.dir])
    let loader = ImagePreviewLoader()
    let initial = try #require(ImagePreviewSource(rows[0]))
    #expect(ImagePreviewSource(rows[1]) == nil)
    #expect(await loader.load(initial) != nil)
    let moved = RenameEngine.rename(rows, scheme: NamingScheme())
    let current = try #require(ImagePreviewSource(moved[0]))
    #expect(await loader.load(initial) == nil)
    #expect(await loader.load(current, enlarged: true) != nil)
    var undo = UndoBatch()
    undo.record(moved, continuingBatch: false)
    let restored = RenameEngine.undo(undo)
    let final = try #require(ImagePreviewSource(restored[0], undoResult: true))
    #expect(await loader.load(final) != nil)
    try Data(contentsOf: replacement).write(to: file, options: .atomic)
    #expect(await loader.load(initial, enlarged: true) == nil)
}

@Test func previewsAreBoundedAndOriented() async throws {
    let f = try Fixture()
    let url = f.dir.appendingPathComponent("Quer.JPG")
    let canvas = try #require(CGContext(data: nil, width: 1200, height: 600, bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    let dst = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(dst, try #require(canvas.makeImage()), [kCGImagePropertyOrientation: 6] as CFDictionary)
    try #require(CGImageDestinationFinalize(dst))
    let rows = await f.plan([url])
    let input = try #require(ImagePreviewSource(rows[0]))
    let loader = ImagePreviewLoader()
    let small = try #require(await loader.load(input))
    let large = try #require(await loader.load(input, enlarged: true))
    #expect(small.width == 40 && small.height == 80)
    #expect(large.width == 320 && large.height == 640)
    #expect(try f.manager.contentsOfDirectory(atPath: f.dir.path) == [url.lastPathComponent])
}

@Test func largeBatch() async throws {
    let f = try Fixture()
    let base = try f.image("0.png")
    let data = try Data(contentsOf: base)
    var inputs = [Selection(base)]
    for index in 1..<10_000 {
        let url = f.dir.appendingPathComponent("\(index).png")
        try data.write(to: url)
        inputs.append(Selection(url))
    }
    let rows = await RenamePlanner.preview(inputs, scheme: NamingScheme())
    #expect(Counts(rows).ready == 10_000)
    #expect(Set(rows.compactMap(\.target)).count == 10_000)
    #expect(try f.manager.contentsOfDirectory(atPath: f.dir.path).count == 10_000)
}

@Test func normalizedExtensionsAndExactUndo() async throws {
    let f = try Fixture()
    let originals = try [
        f.image("Bild.pNg"), f.image("Foto.PNG"), f.image("Berg.JpEG", .jpeg),
        f.image("Film.GiF", .gif), f.image("Scan.TiFf", .tiff), f.image("Maske.bMp", .bmp)
    ]
    var config = NamingScheme()
    config.lowercase = false
    config.uppercase = true
    config.prefix = "URLAUB"
    let plan = await RenamePlanner.preview(originals.map { Selection($0) }, scheme: config)
    let before = try originals.map(f.digest)
    let suffixes = ["png", "png", "jpeg", "gif", "tiff", "bmp"]
    for (row, suffix) in zip(plan, suffixes) {
        let proposed = try #require(row.target)
        #expect(proposed.hasPrefix("URLAUB_"))
        #expect(proposed.hasSuffix("." + suffix))
    }
    let changes = RenameEngine.rename(plan, scheme: config)
    try #require(Counts(changes).success == originals.count)
    let actual = try f.manager.contentsOfDirectory(atPath: f.dir.path)
    #expect(Set(actual) == Set(plan.compactMap(\.target)))
    for (row, hash) in zip(changes, before) {
        let name = try #require(row.target)
        #expect(try f.digest(f.dir.appendingPathComponent(name)) == hash)
    }
    var batch = UndoBatch()
    batch.record(changes, continuingBatch: false)
    #expect(Counts(RenameEngine.undo(batch)).success == originals.count)
    let restored = try f.manager.contentsOfDirectory(atPath: f.dir.path)
    #expect(Set(restored) == Set(originals.map(\.lastPathComponent)))
    #expect(try originals.map(f.digest) == before)
}

@Test func everySupportedSuffixIsLowercase() throws {
    let generator = try #require(NameGenerator(NamingScheme()))
    var rng = SystemRandomNumberGenerator()
    for ext in ImagePolicy.supportedExtensions {
        for form in [ext, ext.uppercased(), ext.prefix(1).uppercased() + ext.dropFirst()] {
            let name = generator.name(extension: form, using: &rng)
            #expect(name.hasSuffix("." + ext))
        }
    }
}

@Test func additionalImageContainers() async throws {
    let f = try Fixture()
    // Minimal 1 × 1 lossless WebP. The system has a decoder but no WebP encoder.
    let webp = f.dir.appendingPathComponent("Pixel.WeBP")
    let pixel = Data([
        0x52, 0x49, 0x46, 0x46, 0x1a, 0, 0, 0, 0x57, 0x45, 0x42, 0x50, 0x56, 0x50, 0x38, 0x4c,
        0x0d, 0, 0, 0, 0x2f, 0, 0, 0, 0x10, 0x07, 0x10, 0x11, 0x11, 0x88, 0x88, 0xfe, 0x07, 0
    ])
    try pixel.write(to: webp, options: .withoutOverwriting)
    let heic = try f.image("Küste.HeIC", .heic)
    let heif = f.dir.appendingPathComponent("Portrait.hEiF")
    try f.manager.copyItem(at: heic, to: heif)
    var originals = [webp, heic, heif]
    let writable = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
    for (ext, type) in [("AvIF", "public.avif"), ("JP2", "public.jpeg-2000"),
                        ("PsD", "com.adobe.photoshop-image"), ("tGa", "com.truevision.tga-image")] {
        if writable.contains(type), let utType = UTType(type) {
            originals.append(try f.image("Beispiel." + ext, utType))
        }
    }
    let before = try originals.map(f.digest)
    let rows = await f.plan(originals)
    for (original, row) in zip(originals, rows) {
        try #require(row.isReady, "Format \(original.pathExtension) – \(row.state)")
        #expect(row.target?.hasSuffix("." + original.pathExtension.lowercased()) == true)
    }
    let output = RenameEngine.rename(rows, scheme: NamingScheme())
    try #require(Counts(output).success == originals.count)
    for (row, hash) in zip(output, before) {
        let name = try #require(row.target)
        #expect(try f.digest(f.dir.appendingPathComponent(name)) == hash)
    }
    var batch = UndoBatch()
    batch.record(output, continuingBatch: false)
    #expect(Counts(RenameEngine.undo(batch)).success == originals.count)
    #expect(try originals.map(f.digest) == before)
    #expect(try Set(f.manager.contentsOfDirectory(atPath: f.dir.path)) == Set(originals.map(\.lastPathComponent)))
}

@Test func collisionRespectsLocalCaseRules() throws {
    let f = try Fixture()
    let input = try f.image("Quelle.PnG")
    let upper = try f.image(NamingScheme().prefix.uppercased() + "_9999.PNG")
    let directory = try Directory(f.dir)
    var scheme = NamingScheme()
    scheme.lowercase = false
    scheme.length = 4
    var allocator = NameAllocator(scheme)
    var rng = Repeatable()
    let plan = try allocator.plan(Selection(input), FileInspector().inspect(input), using: &rng)
    #expect(plan.state == (directory.sensitive ? .ready : .skipped(.exhausted)))
    #expect(f.manager.fileExists(atPath: upper.path))
    #expect(f.manager.fileExists(atPath: input.path))
}

@Test func collisionWithNormalizedSuffix() throws {
    let f = try Fixture()
    let original = try f.image("Quelle.pNg")
    var scheme = NamingScheme()
    scheme.lowercase = false
    scheme.length = 4
    let occupied = try f.image("imgshfl_9999.png")
    let before = try f.digest(occupied)
    var allocator = NameAllocator(scheme)
    var rng = Repeatable()
    let result = try allocator.plan(Selection(original), FileInspector().inspect(original), using: &rng)
    #expect(result.state == .skipped(.exhausted))
    #expect(try f.digest(occupied) == before)
    #expect(f.manager.fileExists(atPath: original.path))
}

@Test @MainActor func multiFileDrop() async throws {
    let f = try Fixture()
    let urls = try [f.image("Übung 🍎 #1.pNg"), f.image("IMG 2.Jpeg", .jpeg)]
    let providers = urls.map { NSItemProvider(object: $0 as NSURL) }
    let selection: [Selection] = await withCheckedContinuation { continuation in
        _ = DropReceiver(providers: providers) { continuation.resume(returning: $0) }
    }
    #expect(selection.compactMap(\.url).map(\.path) == urls.map(\.path))
    let rows = await RenamePlanner.preview(selection, scheme: NamingScheme())
    #expect(Counts(rows).ready == 2)
    #expect(try f.manager.contentsOfDirectory(atPath: f.dir.path).count == 2)
}

@Test func stopBetweenFiles() async throws {
    let f = try Fixture()
    let urls = try (1...24).map { try f.image("Bild\($0).png") }
    let plan = await f.plan(urls)
    let result = await Task.detached {
        RenameEngine.rename(plan, scheme: NamingScheme()) { done, _ in
            if done == 16 { withUnsafeCurrentTask { $0?.cancel() } }
        }
    }.value
    #expect(Counts(result).success == 16)
    #expect(Counts(result).skipped == 8)
    var batch = UndoBatch()
    batch.record(result, continuingBatch: false)
    #expect(batch.count == 16)
    #expect(Counts(RenameEngine.undo(batch)).success == 16)
    #expect(try Set(f.manager.contentsOfDirectory(atPath: f.dir.path)) == Set(urls.map(\.lastPathComponent)))
}
