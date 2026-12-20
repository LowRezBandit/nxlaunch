import Foundation

/// Loads cached game metadata (publisher and release year) for the screensaver HUD subtitle.
@MainActor
final class SpotlightMetadataLoader {
    private var loadTask: Task<Void, Never>?

    var onSubtitleChanged: ((_ subtitle: String, _ animated: Bool) -> Void)?
    var onClearSubtitle: (() -> Void)?

    deinit {
        loadTask?.cancel()
    }

    func reset() {
        loadTask?.cancel()
        loadTask = nil
        onClearSubtitle?()
    }

    func load(
        for item: ScreensaverGameItem,
        isCurrentGame: @escaping (_ titleID: String) -> Bool
    ) {
        loadTask?.cancel()
        onClearSubtitle?()

        let titleID = item.entry.titleID
        guard !titleID.isEmpty else { return }

        loadTask = Task { [weak self] in
            let metadata = await MetadataService.shared.cachedMetadata(for: titleID)
            if Task.isCancelled {
                return
            }
            await MainActor.run { [weak self] in
                guard let self, isCurrentGame(titleID) else { return }
                applyMetadata(metadata)
            }
        }
    }

    private func applyMetadata(_ metadata: GameMetadata?) {
        guard let metadata else {
            onClearSubtitle?()
            return
        }
        var parts: [String] = []
        if let publisher = metadata.publisher, !publisher.isEmpty {
            parts.append(publisher)
        }
        if let year = metadata.releaseYear {
            parts.append(year)
        }
        onSubtitleChanged?(parts.joined(separator: " · "), true)
    }
}
