import Foundation
import XCTest
@testable import SudokuCore

final class SudokuCoreTests: XCTestCase {
    func testGenerateAllDifficulties() {
        for difficulty in Difficulty.allCases {
            let puzzle = SudokuEngine.generate(difficulty: difficulty, seed: 42)
            XCTAssertEqual(puzzle.givens.count, 81)
            XCTAssertEqual(puzzle.solution.count, 81)
            XCTAssertTrue(SudokuEngine.isValidCompleteBoard(puzzle.solution))

            let emptyCount = puzzle.givens.filter { $0 == 0 }.count
            XCTAssertGreaterThanOrEqual(emptyCount, 30)
            XCTAssertEqual(SudokuEngine.countSolutions(puzzle.givens, limit: 2), 1)

            for i in 0..<81 where puzzle.givens[i] != 0 {
                XCTAssertEqual(puzzle.givens[i], puzzle.solution[i])
            }
        }
    }

    func testDailyDeterminism() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        let day1 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 13))!
        let day2 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14))!

        let firstRun = SudokuEngine.generateDaily(for: day1, calendar: calendar)
        let secondRun = SudokuEngine.generateDaily(for: day1, calendar: calendar)
        let nextDay = SudokuEngine.generateDaily(for: day2, calendar: calendar)

        XCTAssertEqual(firstRun, secondRun)
        XCTAssertEqual(firstRun.dailyKey, "2026-12-13")
        XCTAssertEqual(nextDay.dailyKey, "2026-12-14")
        XCTAssertNotEqual(firstRun.solution, nextDay.solution)
    }

    func testScoringRules() {
        let first = ScoringSystem.pointsForCorrectPlacement(difficulty: .medium, combo: 1)
        let fifth = ScoringSystem.pointsForCorrectPlacement(difficulty: .medium, combo: 5)
        XCTAssertGreaterThan(fifth, first)

        let cleanFast = ScoringSystem.completionTimeBonus(difficulty: .easy, elapsedSeconds: 120, mistakes: 0)
        let withMistakes = ScoringSystem.completionTimeBonus(difficulty: .easy, elapsedSeconds: 120, mistakes: 2)
        XCTAssertEqual(cleanFast, withMistakes + 250)
    }

    func testLocalScorePersistence() {
        let suiteName = "com.sudoku.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let dec12 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 12))!
        let dec13 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 13))!

        let store = ScoreStore(defaults: defaults, storageKey: "testScores")
        store.record(ScoreEntry(difficulty: .medium, score: 2100, elapsedSeconds: 260, mistakes: 1, date: dec12, dailyKey: "2026-12-12"))
        store.record(ScoreEntry(difficulty: .medium, score: 2480, elapsedSeconds: 222, mistakes: 0, date: dec13, dailyKey: "2026-12-13"))

        let reloaded = ScoreStore(defaults: defaults, storageKey: "testScores")
        let top = reloaded.topScores(for: .medium)
        XCTAssertEqual(top.count, 2)
        XCTAssertEqual(top.first?.score, 2480)
        XCTAssertEqual(reloaded.bestTime(for: .medium), 222)
        XCTAssertEqual(reloaded.highScore(for: .medium), 2480)
        XCTAssertTrue(reloaded.isDailyCompleted(for: "2026-12-13"))
        XCTAssertEqual(reloaded.currentDailyStreak(asOf: dec13, calendar: calendar), 2)
    }

    func testCountSolutionsExactnessOnHardAndUnsolvableBoards() {
        // Arto Inkala's famous hard Sudoku (known unique solution)
        let inkala = [
            8,0,0, 0,0,0, 0,0,0,
            0,0,3, 6,0,0, 0,0,0,
            0,7,0, 0,9,0, 2,0,0,
            0,5,0, 0,0,7, 0,0,0,
            0,0,0, 0,4,5, 7,0,0,
            0,0,0, 1,0,0, 0,3,0,
            0,0,1, 0,0,0, 0,6,8,
            0,0,8, 5,0,0, 0,1,0,
            0,9,0, 0,0,0, 4,0,0
        ]
        XCTAssertEqual(SudokuEngine.countSolutions(inkala, limit: 2), 1)

        var unsolvable = inkala
        // In Inkala's unique solution, (0,1) is 1; placing 2 is locally conflict-free but globally unsolvable.
        unsolvable[1] = 2
        XCTAssertEqual(SudokuEngine.countSolutions(unsolvable, limit: 1), 0)
    }

    func testSavedGameStoreRejectsCorruptedSolutionBoard() {
        let suiteName = "com.sudoku.tests.bad.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SavedGameStore(defaults: defaults, cloudStore: nil, syncOnInit: false)
        let badCells = (0..<81).map { idx in
            SudokuCell(index: idx, value: idx == 0 ? nil : 1, solution: 1, isGiven: false)
        }
        store.save(SavedGameState(
            difficulty: .easy,
            dailyKey: nil,
            cells: badCells,
            elapsedSeconds: 10,
            score: 0,
            combo: 0,
            mistakes: 0,
            scoredCellIndices: []
        ))
        XCTAssertNil(store.load())
    }

    func testLiveDailyStreakResetsAfterMissedDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let dec12 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 12))!
        let dec13 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 13))!
        let dec14 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14))!

        let keys: Set<String> = ["2026-12-11", "2026-12-12"]
        XCTAssertEqual(ScoreStore.currentDailyStreak(completedDailyKeys: keys, asOf: dec12, calendar: calendar), 2)
        XCTAssertEqual(ScoreStore.currentDailyStreak(completedDailyKeys: keys, asOf: dec13, calendar: calendar), 2)
        XCTAssertEqual(ScoreStore.currentDailyStreak(completedDailyKeys: keys, asOf: dec14, calendar: calendar), 0)
    }
}
