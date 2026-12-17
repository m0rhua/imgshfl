import Foundation
import ImageIO

/// Only a verified source or its confirmed new name may supply a preview.
public struct ImagePreviewSource: Equatable, Sendable {
    let url: URL
    let fingerprint: Fingerprint

    public init?(_ row: FileRow, undoResult: Bool = false) {
        guard let original = row.item.url, let expected = row.fingerprint else { return nil }
        if row.state == .renamed || (undoResult && row.state != .restored) {
            guard let target = row.target else { return nil }
            url = original.deletingLastPathComponent().appendingPathComponent(target, isDirectory: false)
        } else {
            url = original
        }
        fingerprint = expected
    }
}

/// Serial decoding limits peak memory when scrolling through large batches.
public actor ImagePreviewLoader {
    public init() {}

    public func load(_ input: ImagePreviewSource, enlarged: Bool = false) -> CGImage? {
        guard !Task.isCancelled else { return nil }
        return autoreleasepool {
            do {
                let source = try ImagePolicy.source(input.url, expected: input.fingerprint)
                _ = try Conversion.Size(source, limit: 32_767)
                guard !Task.isCancelled else { return nil }
                let options: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: enlarged ? 640 : 80,
                    kCGImageSourceShouldCacheImmediately: true
                ]
                return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            } catch {
                return nil
            }
        }
    }
}
