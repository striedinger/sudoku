# Sudoku (iOS · Liquid Glass)

A minimal, first-party Apple-style Sudoku app for iOS built with SwiftUI, Liquid Glass, iCloud cross-device sync, and Game Center.

## Features
- **Three Difficulties**: Easy, Medium, and Hard with guaranteed unique-solution puzzle generation and background pre-warming (`PuzzlePool`).
- **Puzzle of the Day**: Deterministic daily seed (`YYYY-MM-DD`) so every player gets the same daily puzzle, complete with a monthly calendar and streak tracker.
- **Draft Notes, Undo & Clear Haptics**: Toggleable 3×3 pencil-mark notes with automatic peer note pruning, full multi-step undo stack, and rewarding tactile haptics + visual pulse on row, column, 3×3 box, and full-digit clears.
- **Cross-Device iCloud Sync**: Lossless union merge for Top Scores & Daily streaks plus timestamped handoff (with tombstone clears) for in-progress games via `NSUbiquitousKeyValueStore`.
- **Game Center**: Difficulty & Daily leaderboards plus achievements (`GameCenterManager`).
- **Number-First (Digit Lock)**: Long-press any `1–9` key to lock that digit for rapid tapping across the board; automatically unlocks when all 9 placements are filled.
- **Explainable Smart Hints**: `HintEngine` identifies conflict corrections, naked singles, and hidden singles (box/row/column) and explains *why* before you apply the move.
- **Settings & Gameplay Controls**: Minimal Settings sheet synced via iCloud for Mistake Highlighting, Auto-Prune Notes, 3-Mistake Limit, Haptics, and subtle procedural Sound Effects (respecting the hardware mute switch).
- **Home & Lock Screen Widgets**: `SudokuWidget` (`WidgetKit`) with Small, Medium, Lock Screen Circular, and Lock Screen Rectangular views that display today's Daily status and streak and deep-link straight into Today's Puzzle via `sudoku://daily`.
- **iPad & Hardware Keyboard**: Responsive regular-width centering plus full keyboard navigation (`Arrow`/`WASD`, `1–9`, `Delete`, `N` for Notes, `H` for Hint, `Z` for Undo).
- **Apple-Native Liquid Glass UI**: Uses iOS 26 `.glassEffect()` and `GlassEffectContainer` for floating controls with an adaptive Light/Dark `.ultraThinMaterial` fallback on iOS 18–25, plus Light/Dark/Tinted 1024×1024 app icons and a minimal splash screen.

## Xcode & App Store Connect Setup
1. Open `Sudoku.xcodeproj` in Xcode and select your **Team** under **Signing & Capabilities** for both the **Sudoku** and **SudokuWidgetExtension** targets.
2. Verify **iCloud → Key-value storage** is enabled on **Sudoku** and **App Groups → `group.com.striedinger.sudoku`** is enabled on both **Sudoku** and **SudokuWidgetExtension** (entitlements are preconfigured in `Sudoku/Sudoku.entitlements` and `SudokuWidget/SudokuWidget.entitlements`).
3. Add the **Game Center** capability under **Signing & Capabilities**, then configure these IDs in App Store Connect:
   - **Leaderboards**: `sudoku.easy.score`, `sudoku.medium.score`, `sudoku.hard.score`, `sudoku.daily.score` (Daily Recurring)
   - **Achievements**: `sudoku.ach.firstSolve`, `sudoku.ach.cleanSolve`, `sudoku.ach.hardMaster`, `sudoku.ach.dailyStreak7`
