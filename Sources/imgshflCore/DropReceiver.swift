import Foundation
import UniformTypeIdentifiers

@MainActor
public final class DropReceiver {
    private var results: [Selection?]
    private var remaining: Int
    private let complete: @MainActor ([Selection]) -> Void

    public init(providers: [NSItemProvider], complete: @escaping @MainActor ([Selection]) -> Void) {
        self.results = Array(repeating: nil, count: providers.count)
        self.remaining = providers.count
        self.complete = complete
        guard !providers.isEmpty else { complete([]); return }
        // Initiate every request inside onDrop, before the pasteboard grant expires.
        for (index, provider) in providers.enumerated() {
            let name = provider.suggestedName ?? "Datei \(index + 1)"
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { @Sendable [self] value, _ in
                let url: URL?
                if let original = value as? URL { url = original }
                else if let data = value as? Data { url = URL(dataRepresentation: data, relativeTo: nil) }
                else { url = nil }
                Task { @MainActor in
                    guard results[index] == nil else { return }
                    if let url, url.isFileURL {
                        results[index] = Selection(url)
                    } else { results[index] = Selection(nil, name: name) }
                    remaining -= 1
                    if remaining == 0 { complete(results.compactMap { $0 }) }
                }
            }
        }
    }
}
