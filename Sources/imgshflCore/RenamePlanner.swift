import Foundation
import Darwin

public struct Selection: Identifiable, Sendable {
    public let id: UUID
    public let url: URL?
    public let label: String

    public init(_ url: URL?, name: String = "Datei") {
        id = UUID()
        self.url = url
        label = url?.lastPathComponent ?? name
    }
}

public enum RowState: Equatable, Sendable {
    case ready, needsAccess, retry, renamed, converted, restored
    case skipped(FileIssue), failed(FileIssue)

    public var reason: FileIssue? {
        switch self {
        case .skipped(let problem), .failed(let problem): problem
        case .needsAccess: .access
        case .retry: .taken
        default: nil
        }
    }

    var actionable: Bool { self == .ready || self == .retry }
    static func issue(_ issue: FileIssue) -> Self {
        if issue == .access { return .needsAccess }
        return issue.isFailure ? .failed(issue) : .skipped(issue)
    }
}

public struct FileRow: Identifiable, Sendable {
    public let item: Selection
    public var id: UUID { item.id }
    public internal(set) var target: String?
    public internal(set) var state: RowState
    public var isReady: Bool { state.actionable }
    public internal(set) var conversion: Conversion?
    var fingerprint: Fingerprint?
    var parent: FileID?
    var namingScheme: NamingScheme?

    init(_ item: Selection, _ state: RowState, target: String? = nil,
         fingerprint: Fingerprint? = nil, parent: FileID? = nil,
         conversion: Conversion? = nil, namingScheme: NamingScheme? = nil) {
        self.item = item
        self.state = state
        self.target = target
        self.fingerprint = fingerprint
        self.parent = parent
        self.conversion = conversion
        self.namingScheme = namingScheme
    }
}

public struct Counts: Equatable, Sendable {
    public private(set) var total = 0
    public private(set) var ready = 0
    public private(set) var success = 0
    public private(set) var skipped = 0
    public private(set) var failed = 0
    public private(set) var needsAccess = 0

    public init(_ rows: [FileRow] = []) {
        total = rows.count
        for row in rows {
            switch row.state {
            case .ready: ready += 1
            case .retry: ready += 1; skipped += 1
            case .needsAccess: needsAccess += 1; skipped += 1
            case .restored, .renamed, .converted: success += 1
            case .skipped: skipped += 1
            case .failed: failed += 1
            }
        }
    }
}

public typealias ProgressHandler = @Sendable (Int, Int) -> Void

public enum RenamePlanner {
    // Limit both concurrent reads and the number of short-lived worker tasks.
    public static func preview(_ inputs: [Selection], scheme: NamingScheme,
                               keeping previous: [FileRow] = [], converting: Conversion? = nil,
                               progress: @escaping ProgressHandler = { _, _ in }) async -> [FileRow] {
        let inspector = FileInspector()
        var results = [FileInspector.Inspection](repeating: .failure(.cancelled), count: inputs.count)
        let chunk = 32
        let workers = 4
        for start in stride(from: 0, to: inputs.count, by: chunk * workers) {
            if Task.isCancelled { return [] }
            let end = min(start + chunk * workers, inputs.count)
            await withTaskGroup(of: (Int, [FileInspector.Inspection]).self) { group in
                for index in stride(from: start, to: end, by: chunk) {
                    let part = inputs[index..<min(index + chunk, end)]
                    group.addTask {
                        let found = part.map { item -> FileInspector.Inspection in
                            guard !Task.isCancelled else { return .failure(.cancelled) }
                            guard let url = item.url else { return .failure(.unavailable) }
                            return autoreleasepool {
                                inspector.inspect(url, converting: converting)
                            }
                        }
                        return (index, found)
                    }
                }
                for await (index, found) in group {
                    results.replaceSubrange(index..<(index + found.count), with: found)
                }
            }
            progress(end, inputs.count * 2)
        }
        let prior = Dictionary(previous.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<FileID>()
        var allocator = NameAllocator(scheme, converting: converting)
        var rng = SystemRandomNumberGenerator()
        var rows = [FileRow]()
        rows.reserveCapacity(inputs.count)
        for (index, item) in inputs.enumerated() {
            if Task.isCancelled { return [] }
            switch results[index] {
            case .failure(let issue, let fingerprint):
                rows.append(FileRow(item, .issue(issue), fingerprint: fingerprint))
            case .success(let fingerprint):
                guard seen.insert(fingerprint.id).inserted else {
                    rows.append(FileRow(item, .skipped(.duplicate), fingerprint: fingerprint))
                    continue
                }
                let old = prior[item.id]
                let keep = old?.fingerprint == fingerprint
                    && (converting?.useScheme == false || old?.namingScheme == scheme)
                    && old?.conversion?.format == converting?.format
                    && old?.conversion?.useScheme == converting?.useScheme ? old?.target : nil
                rows.append(allocator.plan(item, fingerprint, preserving: keep, using: &rng))
            }
            if index.isMultiple(of: 64) { progress(inputs.count + index, inputs.count * 2) }
        }
        progress(inputs.count * 2, inputs.count * 2)
        return rows
    }
}

struct NameAllocator {
    private let scheme: NamingScheme
    private let generator: NameGenerator?
    private var reserved = [FileID: Set<String>]()
    private var last: Directory?
    private var blocked = [URL: FileIssue]()
    private var used = [FileID: [String: Int]]()

    private let conversion: Conversion?
    init(_ scheme: NamingScheme, converting: Conversion? = nil) {
        self.scheme = scheme
        generator = NameGenerator(scheme)
        conversion = converting
    }

    private mutating func directory(_ url: URL) throws -> Directory {
        if let last, last.url == url { return last }
        if let issue = blocked[url] { throw issue }
        do {
            let folder = try Directory(url)
            last = folder
            return folder
        } catch let issue as FileIssue {
            blocked[url] = issue
            throw issue
        }
    }

    mutating func plan<R: RandomNumberGenerator>(_ item: Selection, _ fingerprint: Fingerprint,
                                                preserving: String? = nil, using rng: inout R) -> FileRow {
        guard let generator, let url = item.url else { return FileRow(item, .skipped(.invalidScheme)) }
        let ext = conversion?.format.rawValue ?? url.pathExtension.lowercased()
        let useOriginal = conversion?.useScheme == false
        let stem = url.deletingPathExtension().lastPathComponent
        func candidate(_ index: Int, rng: inout R) -> String {
            guard useOriginal else { return generator.name(extension: ext, using: &rng) }
            return stem + (index == 0 ? "" : "-\(index + 1)") + "." + ext
        }
        do {
            let parent = try directory(url.deletingLastPathComponent())
            guard try parent.fingerprint(item.label) == fingerprint else { throw FileIssue.changed }
            let namespace = parent.key(for: ext)
            guard useOriginal || (used[parent.id]?[namespace] ?? 0) < generator.capacity(caseSensitive: parent.sensitive)
            else { throw FileIssue.exhausted }
            // Numbered copies advance deterministically. Only random sampling needs a retry limit.
            var retained = preserving
            var attempt = 0
            while useOriginal || attempt < 64 {
                guard !Task.isCancelled else { throw FileIssue.cancelled }
                let name: String
                if let prior = retained {
                    name = prior
                    retained = nil
                } else {
                    name = candidate(attempt, rng: &rng)
                    attempt += 1
                }
                guard name.utf8.count <= parent.nameLimit else { throw FileIssue.tooLong }
                let key = parent.key(for: name)
                guard reserved[parent.id]?.contains(key) != true,
                      try parent.lookup(name) == nil else { continue }
                reserved[parent.id, default: []].insert(key)
                used[parent.id, default: [:]][namespace, default: 0] += 1
                return FileRow(item, .ready, target: name, fingerprint: fingerprint, parent: parent.id,
                               conversion: conversion, namingScheme: useOriginal ? nil : scheme)
            }
            throw FileIssue.exhausted
        } catch let issue as FileIssue {
            let proposed = issue == .access ? (preserving ?? candidate(0, rng: &rng)) : nil
            return FileRow(item, .issue(issue), target: proposed, fingerprint: fingerprint,
                           conversion: conversion, namingScheme: useOriginal ? nil : scheme)
        } catch { return FileRow(item, .failed(.unavailable)) }
    }
}
