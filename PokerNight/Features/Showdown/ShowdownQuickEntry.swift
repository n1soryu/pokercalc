import PokerCore
import SwiftUI

/// A slot in the showdown checker that receives a single card.
enum ShowdownCardDestination: Hashable, Identifiable {
    case board(index: Int)
    case hole(playerID: UUID, index: Int)

    var id: String {
        switch self {
        case let .board(index):
            "board-\(index)"
        case let .hole(playerID, index):
            "\(playerID.uuidString)-\(index)"
        }
    }
}

/// The card counts the quick-entry flow needs to plan the next destination.
struct ShowdownQuickEntryPlayer: Identifiable, Equatable {
    let id: UUID
    let name: String
    var cardCount: Int
}

/// The result of trying to place a card in the current destination.
enum ShowdownQuickEntryOutcome: Equatable {
    case committed
    case duplicateCard
    case unavailableDestination
}

/// A contextual shortcut offered while the board is being entered.
enum ShowdownQuickEntryProgressAction: Equatable {
    case continueToPlayers
    case compareNow
}

/// Pure rank-then-suit progression for the showdown quick-entry sheet.
///
/// The flow owns only the counts needed to plan the next slot. The sheet rebuilds
/// it from live parent state before every commit, so it never duplicates the source
/// of truth for the board or the players.
struct ShowdownQuickEntryFlow: Equatable {
    private(set) var boardCount: Int
    private(set) var players: [ShowdownQuickEntryPlayer]
    private(set) var usedCards: Set<Card>
    private(set) var destination: ShowdownCardDestination?

    init(
        startingAt destination: ShowdownCardDestination,
        boardCount: Int,
        players: [ShowdownQuickEntryPlayer],
        usedCards: Set<Card>
    ) {
        self.boardCount = boardCount
        self.players = players
        self.usedCards = usedCards
        self.destination = destination
    }

    /// True once every required slot has been filled and the sheet should dismiss.
    var isComplete: Bool { destination == nil }

    /// True when the checker can evaluate the current input.
    var canCompareNow: Bool {
        boardCount >= 3 && players.count >= 2 && players.allSatisfy { $0.cardCount == 2 }
    }

    /// The shortcut offered after the third or fourth board card.
    var progressAction: ShowdownQuickEntryProgressAction? {
        guard case .board = destination, (3...4).contains(boardCount) else { return nil }
        if canCompareNow { return .compareNow }
        return players.contains(where: { $0.cardCount < 2 }) ? .continueToPlayers : nil
    }

    /// The first player, in display order, who still needs a hole card.
    var firstIncompletePlayer: ShowdownCardDestination? {
        guard let player = players.first(where: { $0.cardCount < 2 }) else { return nil }
        return .hole(playerID: player.id, index: player.cardCount)
    }

    func isAvailable(rank: Rank, suit: Suit) -> Bool {
        isAvailable(Card(rank: rank, suit: suit))
    }

    func isAvailable(_ card: Card) -> Bool {
        !usedCards.contains(card)
    }

    func label(for destination: ShowdownCardDestination) -> String {
        switch destination {
        case let .board(index):
            switch index {
            case 0: return "Board — Flop card 1"
            case 1: return "Board — Flop card 2"
            case 2: return "Board — Flop card 3"
            case 3: return "Board — Turn"
            default: return "Board — River"
            }
        case let .hole(playerID, index):
            let rawName = players.first(where: { $0.id == playerID })?.name ?? ""
            let name = rawName.isEmpty ? "Player" : rawName
            return "\(name) — Hole card \(index + 1) of 2"
        }
    }

    /// Commits a card to the current destination and plans the next one.
    ///
    /// A duplicate or unusable destination leaves every count and the destination
    /// untouched, so the sheet can show an inline explanation without losing work.
    @discardableResult
    mutating func commit(_ card: Card) -> ShowdownQuickEntryOutcome {
        guard let destination else { return .unavailableDestination }
        guard isAvailable(card) else { return .duplicateCard }

        switch destination {
        case let .board(index):
            guard index == boardCount, boardCount < 5 else {
                return .unavailableDestination
            }
            boardCount += 1
        case let .hole(playerID, index):
            guard let playerIndex = players.firstIndex(where: { $0.id == playerID }),
                  players[playerIndex].cardCount == index,
                  players[playerIndex].cardCount < 2 else {
                return .unavailableDestination
            }
            players[playerIndex].cardCount += 1
        }

        usedCards.insert(card)
        advance(after: destination)
        return .committed
    }

    private mutating func advance(after destination: ShowdownCardDestination) {
        switch destination {
        case .board:
            if boardCount < 5 {
                self.destination = .board(index: boardCount)
            } else {
                self.destination = firstIncompletePlayer
            }
        case let .hole(playerID, index):
            if index == 0 {
                self.destination = .hole(playerID: playerID, index: 1)
            } else if let next = nextIncompletePlayer(after: playerID) {
                self.destination = next
            } else if boardCount >= 3 {
                self.destination = nil
            } else {
                self.destination = .board(index: boardCount)
            }
        }
    }

    private func nextIncompletePlayer(after playerID: UUID) -> ShowdownCardDestination? {
        guard let currentIndex = players.firstIndex(where: { $0.id == playerID }) else {
            return firstIncompletePlayer
        }
        let after = Array(players[(currentIndex + 1)...])
        let before = Array(players[..<currentIndex])
        guard let player = (after + before).first(where: { $0.cardCount < 2 }) else {
            return nil
        }
        return .hole(playerID: player.id, index: player.cardCount)
    }
}

/// A persistent sheet that enters consecutive cards by rank, then suit.
struct QuickCardEntryView: View {
    @Binding private var board: [Card]
    @Binding private var players: [DraftPlayer]
    private let onClose: () -> Void

    @State private var destination: ShowdownCardDestination
    @State private var selectedRank: Rank?
    @State private var errorMessage: String?
    @ScaledMetric(relativeTo: .body) private var suitCellMinimum: CGFloat = 84

    private static let pokerOrderedRanks = Rank.allCases.sorted(by: >)

    init(
        board: Binding<[Card]>,
        players: Binding<[DraftPlayer]>,
        startingDestination: ShowdownCardDestination,
        onClose: @escaping () -> Void
    ) {
        _board = board
        _players = players
        _destination = State(initialValue: startingDestination)
        self.onClose = onClose
    }

    private var flow: ShowdownQuickEntryFlow {
        ShowdownQuickEntryFlow(
            startingAt: destination,
            boardCount: board.count,
            players: players.map {
                ShowdownQuickEntryPlayer(id: $0.id, name: $0.name, cardCount: $0.cards.count)
            },
            usedCards: Set(board + players.flatMap(\.cards))
        )
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Spacing.large) {
                        destinationHeader
                            .id("quick-entry-destination")
                        Button("Done") { onClose() }
                            .buttonStyle(.bordered)
                            .tint(Theme.actionPrimary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        rankGrid
                        suitGrid
                        progressAction
                        inlineError
                    }
                    .padding()
                }
                .themedScreen()
                .navigationTitle("Quick Card Entry")
                .onChange(of: destination) {
                    proxy.scrollTo("quick-entry-destination", anchor: .top)
                }
            }
        }
    }

    private var destinationHeader: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xSmall) {
            Text(flow.label(for: destination))
                .font(.title2.bold())
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(instruction)
                .font(.body)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var instruction: String {
        if let selectedRank {
            return "Choose a suit for the \(selectedRank.name)."
        }
        return "Choose a rank."
    }

    private var rankGrid: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            sectionLabel("Rank")
            LazyVGrid(columns: rankColumns, spacing: Theme.Spacing.small) {
                ForEach(Self.pokerOrderedRanks, id: \.self) { rank in
                    Button {
                        selectedRank = rank
                        errorMessage = nil
                    } label: {
                        Text(rank.shortName)
                    }
                    .buttonStyle(QuickEntryChoiceButtonStyle(isSelected: selectedRank == rank))
                    .accessibilityLabel(rank.name)
                    .accessibilityAddTraits(selectedRank == rank ? .isSelected : [])
                }
            }
        }
    }

    private var suitGrid: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            sectionLabel("Suit")
            LazyVGrid(columns: suitColumns, spacing: Theme.Spacing.small) {
                ForEach(Suit.allCases, id: \.self) { suit in
                    let card = selectedRank.map { Card(rank: $0, suit: suit) }
                    let isUsed = card.map { !flow.isAvailable($0) } ?? false
                    Button {
                        chooseSuit(suit)
                    } label: {
                        VStack(spacing: 2) {
                            Text(suit.symbol)
                                .font(.title2)
                                .foregroundStyle(suitColor(suit))
                            Text(isUsed ? "Used" : suit.rawValue.capitalized)
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .buttonStyle(QuickEntryChoiceButtonStyle(isSelected: false))
                    .disabled(selectedRank == nil || isUsed)
                    .accessibilityLabel(suitAccessibilityLabel(suit))
                    .accessibilityValue(suitAccessibilityValue(isUsed: isUsed))
                    .accessibilityHint(suitAccessibilityHint(isUsed: isUsed))
                }
            }
        }
    }

    @ViewBuilder
    private var progressAction: some View {
        if let action = flow.progressAction {
            Button {
                switch action {
                case .continueToPlayers:
                    if let next = flow.firstIncompletePlayer {
                        destination = next
                    }
                case .compareNow:
                    onClose()
                }
            } label: {
                Text(action == .compareNow ? "Compare now" : "Continue to players")
            }
            .buttonStyle(ThemedButtonStyle(kind: .outline))
        }
    }

    @ViewBuilder
    private var inlineError: some View {
        if let errorMessage {
            Text(errorMessage)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.destructive)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var rankColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: Theme.Spacing.small), count: 4)
    }

    private var suitColumns: [GridItem] {
        [GridItem(.adaptive(minimum: suitCellMinimum), spacing: Theme.Spacing.small)]
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.headline)
            .foregroundStyle(Theme.textPrimary)
            .accessibilityAddTraits(.isHeader)
    }

    private func chooseSuit(_ suit: Suit) {
        guard let rank = selectedRank else { return }
        let target = destination
        let card = Card(rank: rank, suit: suit)
        var updated = flow

        switch updated.commit(card) {
        case .duplicateCard:
            errorMessage = "That card is already used. Choose another suit."
        case .unavailableDestination:
            errorMessage = "That slot can no longer accept a card. Tap Done and try again."
        case .committed:
            guard assign(card, to: target) else {
                errorMessage = "That slot can no longer accept a card. Tap Done and try again."
                return
            }
            selectedRank = nil
            errorMessage = nil
            if let next = updated.destination {
                destination = next
            } else {
                onClose()
            }
        }
    }

    private func assign(_ card: Card, to target: ShowdownCardDestination) -> Bool {
        switch target {
        case let .board(index):
            guard index == board.count, board.count < 5 else { return false }
            board.append(card)
            return true
        case let .hole(playerID, index):
            guard let playerIndex = players.firstIndex(where: { $0.id == playerID }),
                  players[playerIndex].cards.count == index,
                  players[playerIndex].cards.count < 2 else { return false }
            players[playerIndex].cards.append(card)
            return true
        }
    }

    private func suitColor(_ suit: Suit) -> Color {
        suit == .hearts || suit == .diamonds ? Theme.suitRed : Theme.textPrimary
    }

    private func suitAccessibilityLabel(_ suit: Suit) -> String {
        guard let selectedRank else { return suit.rawValue.capitalized }
        return "\(selectedRank.name) of \(suit.rawValue)"
    }

    private func suitAccessibilityValue(isUsed: Bool) -> String {
        if selectedRank == nil { return "Unavailable until a rank is chosen" }
        return isUsed ? "Already used" : "Available"
    }

    private func suitAccessibilityHint(isUsed: Bool) -> String {
        if selectedRank == nil { return "Choose a rank first." }
        if isUsed { return "This card is already in the showdown and cannot be chosen." }
        return "Double tap to place this card in the selected slot."
    }
}

/// A compact, fixed-footprint choice control for ranks and suits.
private struct QuickEntryChoiceButtonStyle: ButtonStyle {
    let isSelected: Bool

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.control)

        return configuration.label
            .font(.title3.weight(isSelected ? .bold : .semibold))
            .foregroundStyle(Theme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(isSelected ? Theme.currentActorSurface : Theme.surfacePrimary, in: shape)
            .overlay {
                shape.stroke(
                    isSelected ? Theme.currentActorBorder : Theme.borderStrong,
                    lineWidth: isSelected ? 2 : 1
                )
            }
            .contentShape(shape)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
