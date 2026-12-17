import Testing
import Darwin
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import CryptoKit
@testable import imgshflCore

private let defaults = NamingScheme()

@Test(arguments: OutputFormat.allCases)
func conversionCreatesValidCopy(format: OutputFormat) async throws {
    let f = try Fixture()
    let source = try format == .png ? f.image("Grüße & 20%.JpEg", .jpeg) : f.image("Grüße & 20%.pNg")
    let original = try f.digest(source)
    let rows = await RenamePlanner.preview([Selection(source)], scheme: defaults, converting: Conversion(format: format))
    try #require(rows[0].target == "Grüße & 20%." + format.rawValue)
    let output = f.dir.appendingPathComponent(try #require(rows[0].target))
    #expect(!f.manager.fileExists(atPath: output.path))
    let result = RenameEngine.convert(rows, scheme: defaults)
    try #require(result[0].state == .converted, "\(format) – \(result[0].state)")
    #expect(try f.digest(source) == original)
    let check = try #require(CGImageSourceCreateWithURL(output as CFURL, nil))
    #expect(CGImageSourceGetType(check) as String? == format.identifier)
    let decoded = try #require(CGImageSourceCreateImageAtIndex(check, 0, nil))
    #expect(decoded.width == 48 && decoded.height == 48)
    #expect(try f.manager.contentsOfDirectory(atPath: f.dir.path).count == 2)
    var undo = UndoBatch()
    undo.record(result, continuingBatch: false)
    #expect(undo.count == 0)
}

@Test func jpegFamilyToWebP() async throws {
    let f = try Fixture()
    let files = try [f.image("Motiv.JPG", .jpeg), f.image("Motiv.JpEg", .jpeg), f.image("Urlaub.HEIC", .heic)]
    let before = try files.map(f.digest)
    let rows = await RenamePlanner.preview(files.map { Selection($0) }, scheme: defaults,
                                          converting: Conversion(format: .webp, quality: .lossless))
    #expect(rows.compactMap(\.target) == ["Motiv.webp", "Motiv-2.webp", "Urlaub.webp"])
    let result = RenameEngine.convert(rows, scheme: defaults)
    try #require(Counts(result).success == 3)
    #expect(try files.map(f.digest) == before)
    for row in result {
        let path = f.dir.appendingPathComponent(try #require(row.target))
        let bytes = try Data(contentsOf: path)
        #expect(String(decoding: bytes[0..<4], as: UTF8.self) == "RIFF")
        #expect(String(decoding: bytes[8..<12], as: UTF8.self) == "WEBP")
        let check = try #require(CGImageSourceCreateWithData(bytes as CFData, nil))
        #expect(CGImageSourceCreateImageAtIndex(check, 0, nil) != nil)
    }
}

@Test func conversionKeepsBothFilesWhenNameBecomesOccupied() async throws {
    let f = try Fixture()
    let source = try f.image("Urlaub.JPG", .jpeg)
    let occupied = try f.image("Urlaub.webp")
    let before = try [source, occupied].map(f.digest)
    let rows = await RenamePlanner.preview([Selection(source)], scheme: defaults, converting: Conversion())
    try #require(rows[0].target == "Urlaub-2.webp")
    let late = f.dir.appendingPathComponent("Urlaub-2.webp")
    let owner = Data("belegt".utf8)
    try owner.write(to: late, options: .withoutOverwriting)
    let result = RenameEngine.convert(rows, scheme: defaults)
    #expect(result[0].state == .retry)
    #expect(result[0].target == "Urlaub-3.webp")
    #expect(!f.manager.fileExists(atPath: f.dir.appendingPathComponent("Urlaub-3.webp").path))
    #expect(RenameEngine.convert(result, scheme: defaults)[0].state == .converted)
    #expect(try Data(contentsOf: late) == owner)
    #expect(try [source, occupied].map(f.digest) == before)
}

@Test func originalNameIsStableAcrossFolderGrant() async throws {
    let f = try Fixture()
    let item = Selection(try f.image("Archiv.pNg"))
    let options = Conversion()
    try #require(chmod(f.dir.path, 0o500) == 0)
    defer { chmod(f.dir.path, 0o700) }
    let pending = await RenamePlanner.preview([item], scheme: defaults, converting: options)
    #expect(pending.first?.state == .needsAccess)
    #expect(pending.first?.target == "Archiv.webp")
    try #require(chmod(f.dir.path, 0o700) == 0)
    let ready = await RenamePlanner.preview([item], scheme: defaults, keeping: pending, converting: options)
    #expect(ready.first?.state == .ready)
    #expect(ready.first?.target == "Archiv.webp")
}

@Test func numberedExportsCanContinueAfter64Copies() async throws {
    let f = try Fixture()
    let item = Selection(try f.image("Foto.PNG"))
    for number in 1...64 {
        let name = number == 1 ? "Foto.webp" : "Foto-\(number).webp"
        try Data("taken".utf8).write(to: f.dir.appendingPathComponent(name), options: .withoutOverwriting)
    }
    let rows = await RenamePlanner.preview([item], scheme: defaults, converting: Conversion())
    #expect(rows.first?.target == "Foto-65.webp")
    #expect(try f.manager.contentsOfDirectory(atPath: f.dir.path).count == 65)
}

@Test func conversionRejectsSourceChangesAndWrongOperation() async throws {
    let f = try Fixture()
    let source = try f.image("Bild.PNG")
    let normal = await f.plan([source])
    let rows = await RenamePlanner.preview([Selection(source)], scheme: defaults,
                                          converting: Conversion(format: .jpeg, useScheme: true))
    #expect(rows[0].target?.hasPrefix("imgshfl_") == true)
    #expect(rows[0].target?.hasSuffix(".jpg") == true)
    #expect(RenameEngine.rename(rows, scheme: defaults)[0].state == .skipped(.invalidScheme))
    #expect(RenameEngine.convert(normal, scheme: defaults)[0].state == .skipped(.invalidScheme))
    let replaced = Data("ausgetauscht".utf8)
    try replaced.write(to: source, options: .atomic)
    #expect(RenameEngine.convert(rows, scheme: defaults)[0].state == .skipped(.changed))
    #expect(try Data(contentsOf: source) == replaced)
    #expect(try f.manager.contentsOfDirectory(atPath: f.dir.path) == ["Bild.PNG"])
}

@Test func conversionSkipsAnimationsAndCurrentFormat() async throws {
    let f = try Fixture()
    let png = try f.image("Eins.PNG")
    let url = f.dir.appendingPathComponent("Zwei.GiF")
    let source = try #require(CGImageSourceCreateWithURL(png as CFURL, nil))
    let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, 2, nil))
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationAddImage(dest, image, nil)
    try #require(CGImageDestinationFinalize(dest))
    let plan = await RenamePlanner.preview([Selection(png), Selection(url)], scheme: defaults,
                                           converting: Conversion(format: .png))
    #expect(plan.map(\.state) == [.skipped(.alreadyConverted), .skipped(.multipleImages)])
    let loader = ImagePreviewLoader()
    for row in plan {
        let source = try #require(ImagePreviewSource(row))
        #expect(await loader.load(source) != nil)
    }
    #expect(Counts(await f.plan([png, url])).ready == 2)
}

@Test func cancellationKeepsOriginalsAndOnlyCompletedCopies() async throws {
    let f = try Fixture()
    let urls = try (1...3).map { try f.image("Foto\($0).PnG") }
    let hashes = try urls.map(f.digest)
    let rows = await RenamePlanner.preview(urls.map { Selection($0) }, scheme: defaults, converting: Conversion())
    let result = await Task.detached {
        RenameEngine.convert(rows, scheme: defaults) { done, _ in
            if done == 1 { withUnsafeCurrentTask { $0?.cancel() } }
        }
    }.value
    #expect(result.map(\.state) == [.converted, .skipped(.cancelled), .skipped(.cancelled)])
    #expect(try urls.map(f.digest) == hashes)
    let files = try f.manager.contentsOfDirectory(atPath: f.dir.path)
    #expect(Set(files) == Set(urls.map(\.lastPathComponent) + ["Foto1.webp"]))
}

@Test func changingQualityPreservesThePreviewAndUsesNewSettings() async throws {
    let f = try Fixture()
    let selection = [Selection(try f.image("Foto.JPEG", .jpeg))]
    let first = await RenamePlanner.preview(selection, scheme: defaults, converting: Conversion(useScheme: true))
    let lossless = Conversion(useScheme: true, quality: .lossless)
    let updated = await RenamePlanner.preview(selection, scheme: defaults, keeping: first, converting: lossless)
    let name = try #require(first.first?.target)
    #expect(updated.first?.target == name)
    #expect(updated.first?.conversion == lossless)
    try #require(RenameEngine.convert(updated, scheme: defaults)[0].state == .converted)
    let data = try Data(contentsOf: f.dir.appendingPathComponent(name))
    try #require(data.count >= 16)
    #expect(String(decoding: data[12..<16], as: UTF8.self) == "VP8L")
}

@Test func orientationAndMetadata() async throws {
    let f = try Fixture()
    let ctx = try #require(CGContext(data: nil, width: 60, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
                                     space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    let image = try #require(ctx.makeImage())
    let source = f.dir.appendingPathComponent("Hochkant.jpg")
    let dest = try #require(CGImageDestinationCreateWithURL(source as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
    let props: [CFString: Any] = [kCGImagePropertyOrientation: 6,
                                  kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFArtist: "Private-EXIF-Name"]]
    CGImageDestinationAddImage(dest, image, props as CFDictionary)
    try #require(CGImageDestinationFinalize(dest))
    let original = try Data(contentsOf: source)
    let plan = await RenamePlanner.preview([Selection(source)], scheme: defaults, converting: Conversion())
    try #require(RenameEngine.convert(plan, scheme: defaults)[0].state == .converted)
    let data = try Data(contentsOf: f.dir.appendingPathComponent("Hochkant.webp"))
    let output = try #require(CGImageSourceCreateWithData(data as CFData, nil))
    let pixels = try #require(CGImageSourceCreateImageAtIndex(output, 0, nil))
    #expect(pixels.width == 40 && pixels.height == 60)
    #expect(data.range(of: Data("Private-EXIF-Name".utf8)) == nil)
    #expect(try Data(contentsOf: source) == original)
}

@Test func alphaAndWhiteJPEG() async throws {
    let f = try Fixture()
    let ctx = try #require(CGContext(data: nil, width: 48, height: 48, bitsPerComponent: 8, bytesPerRow: 0,
                                     space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    ctx.clear(CGRect(x: 0, y: 0, width: 48, height: 48))
    ctx.setFillColor(red: 1, green: 0, blue: 0, alpha: 0.5)
    ctx.fill(CGRect(x: 24, y: 0, width: 24, height: 48))
    let source = f.dir.appendingPathComponent("Transparent.png")
    let dest = try #require(CGImageDestinationCreateWithURL(source as CFURL, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(dest, try #require(ctx.makeImage()), nil)
    try #require(CGImageDestinationFinalize(dest))
    for format in [OutputFormat.webp, .jpeg, .tiff] {
        let plan = await RenamePlanner.preview([Selection(source)], scheme: defaults, converting: Conversion(format: format))
        try #require(RenameEngine.convert(plan, scheme: defaults)[0].state == .converted)
        let url = f.dir.appendingPathComponent("Transparent." + format.rawValue)
        let ref = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(ref, 0, nil))
        let raster = try #require(CGContext(data: nil, width: 48, height: 48, bitsPerComponent: 8, bytesPerRow: 192,
                                            space: CGColorSpaceCreateDeviceRGB(),
                                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
        raster.draw(image, in: CGRect(x: 0, y: 0, width: 48, height: 48))
        let pixels = try #require(raster.data?.assumingMemoryBound(to: UInt8.self))
        if format == .jpeg {
            #expect(pixels[3] == 255 && pixels[0] > 245 && pixels[1] > 245 && pixels[2] > 245)
        } else {
            #expect(pixels[3] == 0 && (126...130).contains(pixels[36*4+3]))
        }
        withExtendedLifetime(raster) {}
    }
}
