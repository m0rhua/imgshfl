import Foundation
import Darwin

/// A batch contains only confirmed successful moves. References stay inside the process.
public struct UndoBatch: Sendable {
    private(set) var changes: [FileRow] = []
    public init() {}
    public var count: Int { changes.count }
    public var folders: Set<URL> {
        Set(changes.compactMap { $0.item.url?.deletingLastPathComponent() })
    }

    public mutating func record(_ results: [FileRow], continuingBatch: Bool) {
        let additions = results.filter { $0.state == .renamed }
        guard !additions.isEmpty else { return }
        if !continuingBatch { changes = [] }
        let known = Set(changes.map(\.id))
        changes.append(contentsOf: additions.filter { !known.contains($0.id) })
    }

    public mutating func removeRestored(_ results: [FileRow]) {
        let done = Set(results.filter { $0.state == .restored }.map(\.id))
        changes.removeAll { done.contains($0.id) }
    }
}

public enum RenameEngine {
    public static func rename(_ rows: [FileRow], scheme: NamingScheme,
                              progress: ProgressHandler = { _, _ in }) -> [FileRow] {
        process(rows, scheme: scheme, converting: false, progress: progress)
    }

    public static func convert(_ rows: [FileRow], scheme: NamingScheme,
                               progress: ProgressHandler = { _, _ in }) -> [FileRow] {
        process(rows, scheme: scheme, converting: true, progress: progress)
    }

    private static func process(_ rows: [FileRow], scheme: NamingScheme, converting: Bool,
                                progress: ProgressHandler) -> [FileRow] {
        let options = rows.first(where: { $0.isReady })?.conversion
        var result = rows
        var conflicts = [Int]()
        let total = Counts(rows).ready
        var completed = 0
        for (index, row) in rows.enumerated() where row.isReady {
            if Task.isCancelled {
                result[index].state = .skipped(.cancelled)
                continue
            }
            let issue: FileIssue? = autoreleasepool {
                guard converting == (row.conversion != nil), row.conversion == options else {
                    return .invalidScheme
                }
                return converting ? CopyExporter.perform(row) : ExclusiveRenamer.perform(row, undo: false)
            }
            if let issue {
                result[index].state = .issue(issue)
                if issue == .taken { conflicts.append(index) }
            } else {
                result[index].state = converting ? .converted : .renamed
            }
            completed += 1
            if converting || completed.isMultiple(of: 16) || completed == total { progress(completed, total) }
        }
        // A late conflict never authorizes us to substitute an unseen name.
        var allocator = NameAllocator(scheme, converting: options)
        var rng = SystemRandomNumberGenerator()
        for index in conflicts where !Task.isCancelled {
            guard let fingerprint = rows[index].fingerprint else { continue }
            var new = allocator.plan(rows[index].item, fingerprint, using: &rng)
            if new.state == .ready { new.state = .retry }
            result[index] = new
        }
        return result
    }

    public static func undo(_ batch: UndoBatch, progress: ProgressHandler = { _, _ in }) -> [FileRow] {
        var result = [FileRow]()
        for var row in batch.changes.reversed() {
            if Task.isCancelled { row.state = .skipped(.cancelled) }
            else if let problem = autoreleasepool(invoking: { ExclusiveRenamer.perform(row, undo: true) }) {
                row.state = .issue(problem)
            } else { row.state = .restored }
            result.append(row)
            if result.count.isMultiple(of: 16) || result.count == batch.count { progress(result.count, batch.count) }
        }
        return result
    }
}

enum ExclusiveRenamer {
    static func perform(_ row: FileRow, undo: Bool) -> FileIssue? {
        guard row.conversion == nil, let original = row.item.url, let proposed = row.target,
              let expected = row.fingerprint, let folderID = row.parent else { return .changed }
        let folder = original.deletingLastPathComponent()
        let renamed = folder.appendingPathComponent(proposed, isDirectory: false)
        let from = undo ? renamed : original
        let to = undo ? original : renamed
        let coordinator = NSFileCoordinator()
        var coordinationError: NSError?
        var outcome: FileIssue? = .unavailable
        coordinator.coordinate(writingItemAt: from, options: .forMoving,
                               writingItemAt: to, options: [], error: &coordinationError) { source, destination in
            guard source.path.utf8.elementsEqual(from.path.utf8),
                  destination.path.utf8.elementsEqual(to.path.utf8) else {
                outcome = .changed
                return
            }
            do {
                let handle = try Directory(folder)
                guard handle.id == folderID else { throw FileIssue.changed }
                let oldName = source.lastPathComponent
                let newName = destination.lastPathComponent
                guard try handle.lookup(newName) == nil else { throw FileIssue.taken }
                coordinator.item(at: source, willMoveTo: destination)
                try move(in: handle, from: oldName, to: newName, expected: expected)
                coordinator.item(at: source, didMoveTo: destination)
                guard (try? handle.fingerprint(newName)) == expected else {
                    outcome = .uncertain
                    return
                }
                outcome = nil
            } catch let problem as FileIssue { outcome = problem }
            catch { outcome = .uncertain }
        }
        if let coordinationError { return coordinatorIssue(coordinationError) }
        return outcome
    }

    static func coordinatorIssue(_ error: NSError) -> FileIssue {
        if error.domain == NSPOSIXErrorDomain { return .posix(Int32(error.code)) }
        if [NSFileReadNoPermissionError, NSFileWriteNoPermissionError].contains(error.code) { return .access }
        if error.code == NSFileWriteFileExistsError { return .taken }
        if error.code == NSFileWriteOutOfSpaceError { return .diskFull }
        return .unavailable
    }

    /// The kernel check is still required if another process creates the target after lookup.
    static func move(in directory: Directory, from: String, to: String, expected: Fingerprint) throws {
        guard !to.isEmpty, !to.contains("/"), !to.utf8.contains(0), to != ".", to != "..",
              try directory.fingerprint(from) == expected else { throw FileIssue.changed }
        let fd = directory.descriptor
        guard renameatx_np(fd, from, fd, to, UInt32(RENAME_EXCL | RENAME_NOFOLLOW_ANY)) == 0 else {
            throw FileIssue.posix(errno)
        }
    }
}
