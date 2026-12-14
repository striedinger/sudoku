import SwiftUI

struct GameView: View {
    @Bindable var viewModel: GameViewModel
    let onClose: () -> Void
    let onPlayAgain: (() -> Void)?

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @FocusState private var isBoardFocused: Bool

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    var body: some View {
        ZStack {
            AppPalette.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                    .frame(maxWidth: isRegularWidth ? 560 : .infinity)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)

                if let hint = viewModel.activeHint {
                    hintBanner(hint)
                        .frame(maxWidth: isRegularWidth ? 540 : .infinity)
                        .padding(.horizontal, 20)
                        .padding(.top, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                Spacer(minLength: 14)

                SudokuBoardView(
                    cells: viewModel.cells,
                    selectedIndex: viewModel.selectedIndex,
                    recentlyClearedIndices: viewModel.recentlyClearedIndices,
                    hintedIndex: viewModel.activeHint?.cellIndex,
                    highlightMistakes: viewModel.highlightMistakes,
                    isPaused: viewModel.isPaused,
                    onSelect: { viewModel.selectCell($0) }
                )
                .frame(maxWidth: isRegularWidth ? 520 : .infinity)
                .padding(.horizontal, 20)

                Spacer(minLength: 18)

                LiquidGlassGroup(spacing: 12) {
                    VStack(spacing: 18) {
                        actionCapsule
                        numberPad
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, isRegularWidth ? 24 : 16)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.86), value: viewModel.activeHint)

            if viewModel.isPaused {
                pauseOverlay
            }

            if viewModel.isCompleted {
                completionOverlay
            }

            if viewModel.isGameOver {
                gameOverOverlay
            }
        }
        .focusable()
        .focused($isBoardFocused)
        .focusEffectDisabled()
        .onKeyPress { press in
            handleKeyPress(press)
        }
        .onAppear {
            isBoardFocused = true
            viewModel.startTimer()
        }
        .onDisappear {
            viewModel.stopTimer()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active {
                viewModel.setPaused(true)
            }
        }
    }

    // MARK: - Hardware Keyboard Shortcuts (iPad & External Keyboards)

    private func handleKeyPress(_ press: KeyPress) -> KeyPress.Result {
        switch press.key {
        case .upArrow:
            viewModel.moveSelection(dRow: -1, dCol: 0)
            return .handled
        case .downArrow:
            viewModel.moveSelection(dRow: 1, dCol: 0)
            return .handled
        case .leftArrow:
            viewModel.moveSelection(dRow: 0, dCol: -1)
            return .handled
        case .rightArrow:
            viewModel.moveSelection(dRow: 0, dCol: 1)
            return .handled
        case .delete, .deleteForward:
            viewModel.eraseSelected()
            return .handled
        case .escape, .space:
            viewModel.togglePause()
            return .handled
        default:
            break
        }

        let chars = press.characters.lowercased()
        if let digit = Int(chars), (1...9).contains(digit) {
            viewModel.inputDigit(digit)
            return .handled
        }
        if chars == "0" {
            viewModel.eraseSelected()
            return .handled
        }
        if chars == "d" || chars == "n" {
            withAnimation(.easeInOut(duration: 0.18)) {
                viewModel.toggleDraftMode()
            }
            return .handled
        }
        if chars == "h" {
            viewModel.requestHint()
            return .handled
        }
        if chars == "u" || chars == "z" {
            viewModel.undo()
            return .handled
        }
        return .ignored
    }

    // MARK: - Top Navigation Bar

    private var topBar: some View {
        LiquidGlassGroup(spacing: 12) {
            HStack {
                Button(action: onClose) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 42, height: 42)
                        .liquidGlass(in: Circle(), interactive: true)
                }
                .buttonStyle(.plain)

                Spacer()

                GameTimerHeader(viewModel: viewModel)

                Spacer()

                Button {
                    viewModel.togglePause()
                } label: {
                    Image(systemName: viewModel.isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 42, height: 42)
                        .liquidGlass(in: Circle(), interactive: true)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Smart Hint Banner

    private func hintBanner(_ hint: SudokuHint) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "lightbulb.fill")
                .font(.subheadline)
                .foregroundStyle(Color.accentColor)

            VStack(alignment: .leading, spacing: 2) {
                Text(hint.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(hint.explanation)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            Button("Apply") {
                viewModel.applyActiveHint()
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.accentColor, in: Capsule())
            .buttonStyle(.plain)

            Button {
                viewModel.dismissHint()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous), interactive: false)
    }

    // MARK: - Floating Liquid Glass Action Capsule

    private var actionCapsule: some View {
        HStack(spacing: 2) {
            actionButton(
                title: "Undo",
                systemImage: "arrow.uturn.backward",
                isActive: false,
                isDisabled: !viewModel.canUndo
            ) {
                viewModel.undo()
            }

            actionButton(
                title: "Erase",
                systemImage: "eraser",
                isActive: false,
                isDisabled: !viewModel.canErase
            ) {
                viewModel.eraseSelected()
            }

            actionButton(
                title: "Draft",
                systemImage: "pencil",
                isActive: viewModel.isDraftMode,
                isDisabled: false
            ) {
                withAnimation(.easeInOut(duration: 0.18)) {
                    viewModel.toggleDraftMode()
                }
            }

            actionButton(
                title: "Hint",
                systemImage: "lightbulb",
                isActive: viewModel.activeHint != nil,
                isDisabled: !viewModel.isActive
            ) {
                viewModel.requestHint()
            }
        }
        .padding(4)
        .liquidGlass(in: Capsule(), interactive: true)
    }

    private func actionButton(
        title: String,
        systemImage: String,
        isActive: Bool,
        isDisabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .medium))
                Text(title)
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(isActive ? Color.accentColor : Color.primary)
            .opacity(isDisabled ? 0.35 : 1.0)
            .frame(width: isRegularWidth ? 82 : 70, height: 44)
            .background {
                if isActive {
                    Capsule()
                        .fill(Color.accentColor.opacity(0.16))
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
    }

    // MARK: - Two-Row Liquid Glass Number Pad (1–5 / 6–9) with Long-Press Digit Lock

    private var numberPad: some View {
        let remaining = viewModel.remainingCounts
        return VStack(spacing: 12) {
            HStack(spacing: isRegularWidth ? 14 : 10) {
                ForEach(1...5, id: \.self) { digit in
                    digitKey(digit, remaining: remaining[digit] ?? 0)
                }
            }

            HStack(spacing: isRegularWidth ? 14 : 10) {
                ForEach(6...9, id: \.self) { digit in
                    digitKey(digit, remaining: remaining[digit] ?? 0)
                }
            }
        }
    }

    private func digitKey(_ digit: Int, remaining: Int) -> some View {
        let isExhausted = remaining == 0 && !viewModel.isDraftMode
        let isLocked = viewModel.lockedDigit == digit
        let keyWidth: CGFloat = isRegularWidth ? 72 : 60
        let keyHeight: CGFloat = isRegularWidth ? 64 : 58

        return ZStack(alignment: .topTrailing) {
            Text("\(digit)")
                .font(.system(size: isRegularWidth ? 26 : 24, weight: isLocked ? .semibold : .regular))
                .foregroundStyle(isLocked ? Color.accentColor : Color.primary)
                .opacity(isExhausted ? 0.28 : 1.0)
                .frame(width: keyWidth, height: keyHeight)
                .liquidGlass(
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous),
                    tint: isLocked ? .accentColor : nil,
                    interactive: true
                )

            if isLocked {
                Image(systemName: "lock.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(6)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onTapGesture {
            if !isExhausted {
                viewModel.tapDigitKey(digit)
            }
        }
        .onLongPressGesture(minimumDuration: 0.32) {
            if !isExhausted {
                viewModel.toggleDigitLock(digit)
            }
        }
    }

    // MARK: - Overlays

    private var pauseOverlay: some View {
        ZStack {
            Color.black.opacity(0.18).ignoresSafeArea()

            VStack(spacing: 18) {
                Text("Paused")
                    .font(.title2.weight(.semibold))

                Text(TimeFormatter.mmss(viewModel.elapsedSeconds))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)

                Button {
                    viewModel.togglePause()
                } label: {
                    Text("Resume")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 180, height: 46)
                        .background(Color.accentColor, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(28)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 28, style: .continuous), interactive: false)
        }
    }

    private var completionOverlay: some View {
        ZStack {
            Color.black.opacity(0.22).ignoresSafeArea()

            VStack(spacing: 20) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Color.accentColor)

                Text("Puzzle Complete")
                    .font(.title2.weight(.bold))

                HStack(spacing: 24) {
                    VStack(spacing: 4) {
                        Text("TIME")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(TimeFormatter.mmss(viewModel.elapsedSeconds))
                            .font(.headline.monospacedDigit())
                    }

                    VStack(spacing: 4) {
                        Text("SCORE")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text("\(viewModel.score.formatted())")
                            .font(.headline.monospacedDigit())
                    }
                }

                if viewModel.completionBonus > 0 {
                    Text("Includes +\(viewModel.completionBonus) speed & accuracy bonus")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Button(action: onClose) {
                    Text("Done")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 180, height: 46)
                        .background(Color.accentColor, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(28)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 28, style: .continuous), interactive: false)
            .padding(.horizontal, 32)
        }
    }

    private var gameOverOverlay: some View {
        ZStack {
            Color.black.opacity(0.24).ignoresSafeArea()

            VStack(spacing: 18) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.red)

                Text("Game Over")
                    .font(.title2.weight(.bold))

                Text("You reached the 3-mistake limit.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                VStack(spacing: 10) {
                    if let onPlayAgain {
                        Button(action: onPlayAgain) {
                            Text("New Puzzle")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(width: 190, height: 46)
                                .background(Color.accentColor, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    Button(action: onClose) {
                        Text("Back to Home")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .frame(width: 190, height: 42)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(28)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 28, style: .continuous), interactive: false)
            .padding(.horizontal, 32)
        }
    }
}

/// Isolated subview so 1-second timer updates only re-render this header
/// instead of re-evaluating the 9x9 board and keypad every second.
private struct GameTimerHeader: View {
    let viewModel: GameViewModel

    var body: some View {
        VStack(spacing: 2) {
            Text(viewModel.dailyKey != nil ? "Daily · \(viewModel.difficulty.title)" : viewModel.difficulty.title)
                .font(.headline)
                .foregroundStyle(.primary)

            HStack(spacing: 6) {
                Text("\(TimeFormatter.mmss(viewModel.elapsedSeconds))  ·  \(viewModel.score.formatted()) pts")
                if viewModel.threeMistakeLimitEnabled {
                    Text("·  \(viewModel.mistakes)/\(viewModel.maxMistakes)")
                        .foregroundStyle(viewModel.mistakes >= 2 ? .red : .secondary)
                }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }
}
