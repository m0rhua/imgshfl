import Foundation
import CoreGraphics
import ImageIO
import CImageExport

public enum OutputFormat: String, CaseIterable, Sendable {
    case webp = "webp", jpeg = "jpg", png = "png", tiff = "tiff", bmp = "bmp", tga = "tga"

    public var label: String {
        switch self {
        case .webp: "WebP"
        case .jpeg: "JPEG"
        default: rawValue.uppercased()
        }
    }

    var identifier: String {
        switch self {
        case .webp: "org.webmproject.webp"
        case .jpeg: "public.jpeg"
        case .png: "public.png"
        case .tiff: "public.tiff"
        case .bmp: "com.microsoft.bmp"
        case .tga: "com.truevision.tga-image"
        }
    }

    var writer: ImageWriterFormat? {
        switch self {
        case .webp: IMAGE_WRITER_WEBP
        case .jpeg: IMAGE_WRITER_JPEG
        case .png: IMAGE_WRITER_PNG
        case .bmp: IMAGE_WRITER_BMP
        case .tga: IMAGE_WRITER_TGA
        case .tiff: nil
        }
    }

    public var adjustableQuality: Bool { self == .webp || self == .jpeg }
}

/// The options are copied into every ready row, freezing what the user confirmed.
public struct Conversion: Equatable, Sendable {
    public enum Quality: Int, CaseIterable, Sendable {
        case compact = 70, balanced = 85, high = 95, lossless = 0

        public var label: String { self == .lossless ? "Verlustfrei" : "\(rawValue) %" }
    }

    public var format: OutputFormat
    public var useScheme: Bool
    public var quality: Quality

    public init(format: OutputFormat = .webp, useScheme: Bool = false, quality: Quality = .balanced) {
        self.format = format
        self.useScheme = useScheme
        self.quality = quality
    }

    struct Size {
        let width, height: Int
        init(_ source: CGImageSource, limit: Int) throws {
            guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let w = props[kCGImagePropertyPixelWidth] as? Int,
                  let h = props[kCGImagePropertyPixelHeight] as? Int,
                  w > 0, h > 0 else { throw FileIssue.decode }
            guard w <= limit, h <= limit, w * h <= 64_000_000 else { throw FileIssue.imageTooLarge }
            let orientation = props[kCGImagePropertyOrientation] as? Int ?? 1
            (width, height) = (5...8).contains(orientation) ? (h, w) : (w, h)
        }
    }

    func validate(_ source: CGImageSource) throws -> Size {
        guard CGImageSourceGetCount(source) == 1 else { throw FileIssue.multipleImages }
        guard CGImageSourceGetType(source) as String? != format.identifier else { throw FileIssue.alreadyConverted }
        guard format != .jpeg || quality != .lossless else { throw FileIssue.invalidScheme }
        return try Size(source, limit: format == .webp ? 16_383 : 32_767)
    }

    func encoded(source url: URL, expected: Fingerprint) throws -> Data {
        let source = try ImagePolicy.source(url, expected: expected)
        let size = try validate(source)
        let width = size.width, height = size.height
        // Ask Image I/O for the full raster with EXIF orientation applied, never an embedded preview.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: max(width, height),
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard CGImageSourceGetStatus(source) == .statusComplete,
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
              image.width == width, image.height == height,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let canvas = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                     bytesPerRow: width * 4, space: space,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue |
                                                CGBitmapInfo.byteOrder32Big.rawValue)
        else { throw FileIssue.decode }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        if format == .jpeg {
            canvas.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
            canvas.fill(bounds)
        } else {
            canvas.setBlendMode(.copy)
        }
        canvas.interpolationQuality = .none
        canvas.draw(image, in: bounds)
        guard !Task.isCancelled else { throw FileIssue.cancelled }
        let data = try withExtendedLifetime(canvas) { () throws -> Data in
            guard let pixels = canvas.data?.assumingMemoryBound(to: UInt8.self) else { throw FileIssue.encode }
            guard let writer = format.writer else {
                return TIFFWriter.encode(pixels, width: width, height: height)
            }
            var count = 0
            let qualityNumber = quality == .lossless ? 100 : quality.rawValue
            guard let buffer = ImageWriterEncode(writer, pixels, Int32(width), Int32(height), Int32(qualityNumber),
                                         quality == .lossless ? 1 : 0, &count) else { throw FileIssue.encode }
            return Data(bytesNoCopy: buffer, count: count, deallocator: .custom { pointer, _ in
                ImageWriterRelease(writer, pointer.assumingMemoryBound(to: UInt8.self))
            })
        }
        guard !Task.isCancelled else { throw FileIssue.cancelled }
        guard let check = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetType(check) as String? == format.identifier,
              CGImageSourceGetCount(check) == 1,
              CGImageSourceGetStatus(check) == .statusComplete,
              let output = try? Size(check, limit: 32_767), output.width == width, output.height == height
        else { throw FileIssue.encode }
        return data
    }
}

/// Single-strip, little-endian baseline TIFF with associated alpha. No source metadata.
private enum TIFFWriter {
    static func encode(_ bytes: UnsafePointer<UInt8>, width: Int, height: Int) -> Data {
        let count = width * height * 4
        let entries = 15
        let bits = 8 + 2 + entries * 12 + 4
        let resolution = bits + 8
        let raster = resolution + 8
        var data = Data(capacity: raster + count)
        func short(_ value: Int) {
            var word = UInt16(value).littleEndian
            withUnsafeBytes(of: &word) { data.append(contentsOf: $0) }
        }
        func long(_ value: Int) {
            var word = UInt32(value).littleEndian
            withUnsafeBytes(of: &word) { data.append(contentsOf: $0) }
        }
        func entry(_ tag: Int, _ type: Int, _ value: Int, _ items: Int = 1) {
            short(tag); short(type); long(items); long(value)
        }
        short(0x4949); short(42); long(8); short(entries)
        entry(256, 4, width)
        entry(257, 4, height)
        entry(258, 3, bits, 4)
        entry(259, 3, 1)
        entry(262, 3, 2)
        entry(273, 4, raster)
        entry(274, 3, 1)
        entry(277, 3, 4)
        entry(278, 4, height)
        entry(279, 4, count)
        entry(282, 5, resolution)
        entry(283, 5, resolution)
        entry(284, 3, 1)
        entry(296, 3, 2)
        entry(338, 3, 1)
        long(0)
        for _ in 0..<4 { short(8) }
        long(72); long(1)
        data.append(bytes, count: count)
        return data
    }
}
