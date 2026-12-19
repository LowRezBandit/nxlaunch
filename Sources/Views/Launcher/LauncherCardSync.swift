import AppKit

/// Diffs incoming `GameEntry` arrays against existing `GameCardView` instances for `LauncherView`.
@MainActor
enum LauncherCardSync {
    enum Outcome {
        case unchanged(layoutChanged: Bool)
        case reordered(cards: [GameCardView], selectedIndex: Int)
        case rebuilt(cards: [GameCardView], selectedIndex: Int, wasEmpty: Bool)
    }

    struct Callbacks {
        let onSelect: (GameCardView) -> Void
        let onActivate: () -> Void
        let onOptions: () -> Void
        let onIconLoaded: (GameCardView) -> Void
    }

    struct Request {
        let games: [GameEntry]
        let existingCards: [GameCardView]
        let currentSelectedIndex: Int
        let selectedKey: String?
        let layoutChanged: Bool
        let useNeutralBorder: Bool
        let container: NSView
        let callbacks: Callbacks
    }

    static func sync(_ request: Request) -> Outcome {
        let existingKeys = request.existingCards.map { LauncherState.key(for: $0.entry) }
        let incomingKeys = request.games.map { LauncherState.key(for: $0) }

        if !request.existingCards.isEmpty, existingKeys == incomingKeys {
            return .unchanged(layoutChanged: request.layoutChanged)
        }

        if !request.existingCards.isEmpty,
           existingKeys.count == incomingKeys.count,
           Set(existingKeys) == Set(incomingKeys)
        {
            var buckets: [String: [GameCardView]] = [:]
            for card in request.existingCards {
                buckets[LauncherState.key(for: card.entry), default: []].append(card)
            }
            var reordered: [GameCardView] = []
            for key in incomingKeys {
                guard var list = buckets[key], !list.isEmpty else { break }
                reordered.append(list.removeFirst())
                buckets[key] = list
            }
            if reordered.count == request.existingCards.count {
                let nextIndex =
                    request.selectedKey.flatMap { key in
                        request.games.firstIndex(where: { LauncherState.key(for: $0) == key })
                    } ?? 0
                return .reordered(cards: reordered, selectedIndex: nextIndex)
            }
        }

        let wasEmpty = request.existingCards.isEmpty
        request.existingCards.forEach { $0.removeFromSuperview() }
        guard !request.games.isEmpty else {
            return .rebuilt(cards: [], selectedIndex: 0, wasEmpty: wasEmpty)
        }

        var nextCards: [GameCardView] = []
        for game in request.games {
            let card = GameCardView(entry: game)
            card.setUseNeutralBorder(request.useNeutralBorder, animated: false)
            card.onSelect = { [weak card] in
                guard let card else { return }
                request.callbacks.onSelect(card)
            }
            card.onActivate = request.callbacks.onActivate
            card.onOptions = request.callbacks.onOptions
            card.onIconLoaded = { [weak card] in
                guard let card else { return }
                request.callbacks.onIconLoaded(card)
            }
            request.container.addSubview(card)
            nextCards.append(card)
        }

        let nextIndex =
            request.selectedKey.flatMap { key in
                request.games.firstIndex(where: { LauncherState.key(for: $0) == key })
            } ?? min(request.currentSelectedIndex, nextCards.count - 1)
        return .rebuilt(cards: nextCards, selectedIndex: nextIndex, wasEmpty: wasEmpty)
    }
}
