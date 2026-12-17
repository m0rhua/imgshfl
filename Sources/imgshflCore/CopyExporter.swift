import Foundation
import Darwin

/// A conversion only ever publishes a new file. The source is opened for reading.
enum CopyExporter {
    static func perform(_ row: FileRow) -> FileIssue? {
        guard let source = row.item.url, let proposed = row.target, let conversion = row.conversion,
              let expected = row.fingerprint, let folderID = row.parent,
              !proposed.contains("/"), !proposed.utf8.contains(0),
              proposed.hasSuffix("." + conversion.format.rawValue) else { return .changed }
        let folder = source.deletingLastPathComponent()
        let target = folder.appendingPathComponent(proposed, isDirectory: false)
        var problem: FileIssue? = .unavailable
        var error: NSError?
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(readingItemAt: source, options: [], writingItemAt: target,
                               options: [], error: &error) { original, destination in
            guard original.path.utf8.elementsEqual(source.path.utf8),
                  destination.path.utf8.elementsEqual(target.path.utf8) else {
                problem = .changed
                return
            }
            do {
                let parent = try Directory(folder)
                guard parent.id == folderID, try parent.fingerprint(row.item.label) == expected
                else { throw FileIssue.changed }
                guard try parent.lookup(proposed) == nil else { throw FileIssue.taken }
                let bytes = try conversion.encoded(source: original, expected: expected)
                try publish(bytes, in: parent, target: proposed, source: row.item.label, expected: expected)
                problem = nil
            } catch let issue as FileIssue { problem = issue }
            catch { problem = .encode }
        }
        if let error { return ExclusiveRenamer.coordinatorIssue(error) }
        return problem
    }

    private static func publish(_ data: Data, in parent: Directory, target: String,
                                source: String, expected: Fingerprint) throws {
        guard !data.isEmpty else { throw FileIssue.encode }
        guard !Task.isCancelled else { throw FileIssue.cancelled }
        let name = ".imgshfl-" + UUID().uuidString + ".tmp"
        let folder = parent.descriptor
        let fd = openat(folder, name, O_WRONLY | O_CLOEXEC | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw FileIssue.posix(errno) }
        var published = false
        defer {
            // Only our own still-open temporary file can be cleaned up on failure.
            if !published {
                var ours = stat()
                if fstat(fd, &ours) == 0, let current = try? parent.lookup(name),
                   FileID(current) == FileID(ours) {
                    _ = unlinkat(folder, name, 0)
                }
            }
            close(fd)
        }
        try data.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { throw FileIssue.encode }
            var offset = 0
            while offset < bytes.count {
                guard !Task.isCancelled else { throw FileIssue.cancelled }
                let n = write(fd, base.advanced(by: offset), min(1_048_576, bytes.count - offset))
                if n < 0 && errno == EINTR { continue }
                guard n > 0 else { throw FileIssue.posix(n < 0 ? errno : EIO) }
                offset += n
            }
        }
        guard fsync(fd) == 0 else { throw FileIssue.posix(errno) }
        var info = stat()
        guard fstat(fd, &info) == 0 else { throw FileIssue.posix(errno) }
        let copy = try Fingerprint(info)
        guard copy.bytes == data.count, try parent.fingerprint(source) == expected,
              try Directory(parent.url).id == parent.id else { throw FileIssue.changed }
        guard !Task.isCancelled else { throw FileIssue.cancelled }
        try ExclusiveRenamer.move(in: parent, from: name, to: target, expected: copy)
        published = true
        guard (try? parent.fingerprint(target)) == copy else { throw FileIssue.uncertain }
    }
}
