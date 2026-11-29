import Foundation
import PokerCore
import Testing
@testable import PokerNight

struct ShowdownQuickEntryTests {
    private let alice = UUID()
    private let bob = UUID()
    private let carol = UUID()

    private func card(_ notation: String) -> Card {
        Card.parse(notation)[0]
    }

    private func makeFlow(
        startingAt destination: ShowdownCardDestination = .board(index: 0),
        boardCount: Int = 0,
        playerCounts: [Int] = [0, 0],
        usedCards: Set<Card> = []
    ) -> ShowdownQuickEntryFlow {
        let ids = [alice, bob, carol]
        let names = ["Alice", "Bob", "Carol"]
        let players = playerCounts.enumerated().map {
            ShowdownQuickEntryPlayer(id: ids[$0.offset], name: names[$0.offset], cardCount: $0.element)
        }
        return ShowdownQuickEntryFlow(
            startingAt: destination,
            boardCount: boardCount,
            players: players,
            usedCards: usedCards
        )
    }

    private func fourBoardCards() -> Set<Card> {
        [card("As"), card("Kd"), card("Qh"), card("Jc")]
    }

    // MARK: - Board progression

    @Test func boardEntryAdvancesThroughFlopThenTurn() {
        var flow = makeFlow()

        #expect(flow.destination == .board(index: 0))
        #expect(flow.commit(card("As")) == .committed)
        #expect(flow.boardCount == 1)
        #expect(flow.destination == .board(index: 1))

        #expect(flow.commit(card("Kd")) == .committed)
        #expect(flow.boardCount == 2)
        #expect(flow.destination == .board(index: 2))
        #expect(flow.progressAction == nil)

        #expect(flow.commit(card("Qh")) == .committed)
        #expect(flow.boardCount == 3)
        #expect(flow.destination == .board(index: 3))
        #expect(flow.progressAction == .continueToPlayers)
        #expect(!flow.canCompareNow)
    }

    @Test func fifthBoardCardRoutesToTheFirstIncompletePlayer() {
        var flow = makeFlow(
            startingAt: .board(index: 4),
            boardCount: 4,
            playerCounts: [1, 2],
            usedCards: fourBoardCards()
        )

        #expect(flow.commit(card("Tc")) == .committed)
        #expect(flow.boardCount == 5)
        #expect(flow.destination == .hole(playerID: alice, index: 1))
    }

    @Test func fifthBoardCardCompletesWhenEveryPlayerHasTwoCards() {
        var flow = makeFlow(
            startingAt: .board(index: 4),
            boardCount: 4,
            playerCounts: [2, 2],
            usedCards: fourBoardCards()
        )

        #expect(flow.commit(card("Tc")) == .committed)
        #expect(flow.isComplete)
        #expect(flow.destination == nil)
        #expect(flow.canCompareNow)
    }

    // MARK: - Incomplete board branching

    @Test func boardsShorterThanThreeCannotCompare() {
        var flow = makeFlow(playerCounts: [2, 2])

        #expect(!flow.canCompareNow)
        #expect(flow.commit(card("As")) == .committed)
        #expect(!flow.canCompareNow)
        #expect(flow.progressAction == nil)

        #expect(flow.commit(card("Kd")) == .committed)
        #expect(!flow.canCompareNow)
        #expect(flow.progressAction == nil)

        #expect(flow.commit(card("Qh")) == .committed)
        #expect(flow.canCompareNow)
        #expect(flow.progressAction == .compareNow)
        #expect(!flow.isComplete)
    }

    @Test func threeAndFourCardBoardsOfferProgressWithoutRequiringTheRiver() {
        var completePlayers = makeFlow(
            startingAt: .board(index: 2),
            boardCount: 2,
            playerCounts: [2, 2],
            usedCards: [card("As"), card("Kd")]
        )

        completePlayers.commit(card("Qh"))
        #expect(completePlayers.boardCount == 3)
        #expect(completePlayers.destination == .board(index: 3))
        #expect(completePlayers.canCompareNow)
        #expect(completePlayers.progressAction == .compareNow)

        completePlayers.commit(card("Jc"))
        #expect(completePlayers.boardCount == 4)
        #expect(completePlayers.destination == .board(index: 4))
        #expect(completePlayers.canCompareNow)
        #expect(completePlayers.progressAction == .compareNow)
        #expect(!completePlayers.isComplete)

        var incompletePlayers = makeFlow(
            startingAt: .board(index: 2),
            boardCount: 2,
            playerCounts: [0, 2],
            usedCards: [card("As"), card("Kd")]
        )

        incompletePlayers.commit(card("Qh"))
        #expect(incompletePlayers.progressAction == .continueToPlayers)

        incompletePlayers.commit(card("Jc"))
        #expect(incompletePlayers.progressAction == .continueToPlayers)
    }

    @Test func continueToPlayersUsesTheFirstIncompletePlayerInDisplayOrder() {
        let flow = makeFlow(
            startingAt: .board(index: 3),
            boardCount: 3,
            playerCounts: [2, 0, 1]
        )

        #expect(flow.progressAction == .continueToPlayers)
        #expect(flow.firstIncompletePlayer == .hole(playerID: bob, index: 0))
    }

    // MARK: - Player progression

    @Test func holeCardOneAdvancesToTheSamePlayersSecondCard() {
        var flow = makeFlow(
            startingAt: .hole(playerID: alice, index: 0),
            boardCount: 3,
            playerCounts: [0, 2]
        )

        #expect(flow.commit(card("As")) == .committed)
        #expect(flow.players[0].cardCount == 1)
        #expect(flow.destination == .hole(playerID: alice, index: 1))

        #expect(flow.commit(card("Kd")) == .committed)
        #expect(flow.players[0].cardCount == 2)
        #expect(flow.isComplete)
    }

    @Test func completedPlayersAreSkippedAndProgressionWrapsOnce() {
        var flow = makeFlow(
            startingAt: .hole(playerID: carol, index: 0),
            boardCount: 3,
            playerCounts: [0, 2, 0]
        )

        #expect(flow.commit(card("As")) == .committed)
        #expect(flow.destination == .hole(playerID: carol, index: 1))

        #expect(flow.commit(card("Kd")) == .committed)
        #expect(flow.destination == .hole(playerID: alice, index: 0))

        #expect(flow.commit(card("Qh")) == .committed)
        #expect(flow.destination == .hole(playerID: alice, index: 1))

        #expect(flow.commit(card("Jc")) == .committed)
        #expect(flow.isComplete)
    }

    @Test func completingEveryPlayerWithAShortBoardRoutesToTheBoard() {
        var flow = makeFlow(
            startingAt: .hole(playerID: alice, index: 0),
            boardCount: 0,
            playerCounts: [0, 2]
        )

        #expect(flow.commit(card("As")) == .committed)
        #expect(flow.destination == .hole(playerID: alice, index: 1))

        #expect(flow.commit(card("Kd")) == .committed)
        #expect(!flow.isComplete)
        #expect(flow.destination == .board(index: 0))
    }

    @Test func startingFromAPlayerKeepsTheExactTappedSlot() {
        let holeSlot = makeFlow(
            startingAt: .hole(playerID: bob, index: 1),
            boardCount: 2,
            playerCounts: [0, 1]
        )
        #expect(holeSlot.destination == .hole(playerID: bob, index: 1))

        let boardSlot = makeFlow(
            startingAt: .board(index: 3),
            boardCount: 3,
            playerCounts: [2, 2]
        )
        #expect(boardSlot.destination == .board(index: 3))
    }

    // MARK: - Duplicate protection

    @Test func duplicateCardIsRejectedWithoutChangingTheBoardOrDestination() {
        let aceOfSpades = card("As")
        var flow = makeFlow(
            startingAt: .board(index: 1),
            boardCount: 1,
            playerCounts: [2, 2],
            usedCards: [aceOfSpades]
        )
        let before = flow

        #expect(flow.commit(aceOfSpades) == .duplicateCard)
        #expect(flow == before)
        #expect(flow.boardCount == 1)
        #expect(flow.destination == .board(index: 1))
        #expect(!flow.isComplete)
    }

    @Test func duplicateCardIsRejectedWithoutChangingPlayerCounts() {
        let aceOfSpades = card("As")
        var flow = makeFlow(
            startingAt: .hole(playerID: alice, index: 0),
            boardCount: 3,
            playerCounts: [0, 2],
            usedCards: [aceOfSpades]
        )

        #expect(flow.commit(aceOfSpades) == .duplicateCard)
        #expect(flow.players[0].cardCount == 0)
        #expect(flow.destination == .hole(playerID: alice, index: 0))
        #expect(!flow.isComplete)
    }

    @Test func usedSuitIsUnavailableWhileUnusedSuitsRemainAvailable() {
        let flow = makeFlow(playerCounts: [0, 0], usedCards: [card("As")])

        #expect(!flow.isAvailable(rank: .ace, suit: .spades))
        #expect(flow.isAvailable(rank: .ace, suit: .hearts))
        #expect(flow.isAvailable(rank: .ace, suit: .diamonds))
        #expect(flow.isAvailable(rank: .ace, suit: .clubs))
        #expect(flow.isAvailable(rank: .king, suit: .spades))

        let reopened = makeFlow(playerCounts: [0, 0])
        #expect(reopened.isAvailable(rank: .ace, suit: .spades))
    }

    // MARK: - Completion

    @Test(arguments: [3, 4, 5])
    func completeInputIsEvaluable(boardCount: Int) {
        let flow = makeFlow(boardCount: boardCount, playerCounts: [2, 2])
        #expect(flow.canCompareNow)
    }

    @Test func incompleteInputIsNotEvaluable() {
        #expect(!makeFlow(boardCount: 2, playerCounts: [2, 2]).canCompareNow)
        #expect(!makeFlow(boardCount: 3, playerCounts: [1, 2]).canCompareNow)
        #expect(!makeFlow(boardCount: 5, playerCounts: [2, 1]).canCompareNow)
    }

    // MARK: - Ordering and multiple players

    @Test func prefilledPlayerOrderAndNamesArePreserved() {
        var flow = makeFlow(
            startingAt: .board(index: 4),
            boardCount: 4,
            playerCounts: [0, 2, 0],
            usedCards: fourBoardCards()
        )

        #expect(flow.players.map(\.name) == ["Alice", "Bob", "Carol"])

        #expect(flow.commit(card("Tc")) == .committed)
        #expect(flow.destination == .hole(playerID: alice, index: 0))
        #expect(flow.players.map(\.name) == ["Alice", "Bob", "Carol"])

        #expect(flow.commit(card("9h")) == .committed)
        #expect(flow.commit(card("8d")) == .committed)
        #expect(flow.destination == .hole(playerID: carol, index: 0))
        #expect(flow.players.map(\.name) == ["Alice", "Bob", "Carol"])
    }

    @Test func threePlayerFlowVisitsEveryIncompletePlayerInDisplayOrder() {
        var flow = makeFlow(
            startingAt: .board(index: 4),
            boardCount: 4,
            playerCounts: [0, 0, 0],
            usedCards: fourBoardCards()
        )

        #expect(flow.commit(card("Tc")) == .committed)
        #expect(flow.destination == .hole(playerID: alice, index: 0))
        #expect(flow.commit(card("9h")) == .committed)
        #expect(flow.destination == .hole(playerID: alice, index: 1))
        #expect(flow.commit(card("8d")) == .committed)
        #expect(flow.destination == .hole(playerID: bob, index: 0))
        #expect(flow.commit(card("7c")) == .committed)
        #expect(flow.destination == .hole(playerID: bob, index: 1))
        #expect(flow.commit(card("6s")) == .committed)
        #expect(flow.destination == .hole(playerID: carol, index: 0))
        #expect(flow.commit(card("5h")) == .committed)
        #expect(flow.destination == .hole(playerID: carol, index: 1))
        #expect(flow.commit(card("4d")) == .committed)
        #expect(flow.isComplete)
    }

    // MARK: - Labels

    @Test func destinationLabelsIdentifyBoardAndPlayerSlots() {
        let flow = makeFlow(boardCount: 2, playerCounts: [1, 0])

        #expect(flow.label(for: .board(index: 0)) == "Board — Flop card 1")
        #expect(flow.label(for: .board(index: 1)) == "Board — Flop card 2")
        #expect(flow.label(for: .board(index: 2)) == "Board — Flop card 3")
        #expect(flow.label(for: .board(index: 3)) == "Board — Turn")
        #expect(flow.label(for: .board(index: 4)) == "Board — River")
        #expect(flow.label(for: .hole(playerID: bob, index: 0)) == "Bob — Hole card 1 of 2")
        #expect(flow.label(for: .hole(playerID: bob, index: 1)) == "Bob — Hole card 2 of 2")
    }
}
