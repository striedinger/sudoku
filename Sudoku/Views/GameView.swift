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
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height && geo.size.width >= 560

            ZStack {
                AppPalette.canvas.ignoresSafeArea()

                if isLandscape {
                    landscapeBody(containerSize: geo.size)
                } else {
                    portraitBody
                }

                if viewModel.isPaused {
                    pauseOverlay
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        .zIndex(2)
                }

                if viewModel.isCompleted {
                    GrandFinaleCelebrationView()
                        .zIndex(2.5)

                    completionOverlay
                        .transition(.opacity.combined(with: .scale(scale: 0.94)))
                        .zIndex(3)
                }

                if viewModel.isGameOver {
                    gameOverOverlay
                        .transition(.opacity.combined(with: .scale(scale: 0.94)))
                        .zIndex(3)
                }
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: viewModel.isPaused)
        .animation(.spring(response: 0.36, dampingFraction: 0.84), value: viewModel.isCompleted)
        .animation(.spring(response: 0.36, dampingFraction: 0.84), value: viewModel.isGameOver)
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

    // MARK: - Portrait Layout

    private var portraitBody: some View {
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
                clearEvent: viewModel.clearEvent,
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
    }

    // MARK: - Landscape & iPad Split-View Layout

    private func landscapeBody(containerSize: CGSize) -> some View {
        let boardSide = min(containerSize.height - 84, containerSize.width * 0.52, 540)
        return VStack(spacing: 10) {
            topBar
                .padding(.horizontal, 24)
                .padding(.top, 6)

            HStack(alignment: .center, spacing: 28) {
                SudokuBoardView(
                    cells: viewModel.cells,
                    selectedIndex: viewModel.selectedIndex,
                    recentlyClearedIndices: viewModel.recentlyClearedIndices,
                    clearEvent: viewModel.clearEvent,
                    hintedIndex: viewModel.activeHint?.cellIndex,
                    highlightMistakes: viewModel.highlightMistakes,
                    isPaused: viewModel.isPaused,
                    onSelect: { viewModel.selectCell($0) }
                )
                .frame(width: max(220, boardSide), height: max(220, boardSide))

                VStack(spacing: 16) {
                    if let hint = viewModel.activeHint {
                        hintBanner(hint)
                            .frame(maxWidth: 360)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    LiquidGlassGroup(spacing: 12) {
                        VStack(spacing: 16) {
                            actionCapsule
                            numberPad
                        }
                    }
                }
                .frame(maxWidth: 380)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.86), value: viewModel.activeHint)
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
                Button {
                    Haptics.toggleAction()
                    onClose()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 42, height: 42)
                        .liquidGlass(in: Circle(), interactive: true)
                }
                .buttonStyle(TactileScaleButtonStyle(pressedScale: 0.92))

                Spacer()

                GameTimerHeader(viewModel: viewModel)

                Spacer()

                Button {
                    viewModel.togglePause()
                } label: {
                    Image(systemName: viewModel.isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 42, height: 42)
                        .liquidGlass(in: Circle(), interactive: true)
                }
                .buttonStyle(TactileScaleButtonStyle(pressedScale: 0.92))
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
            .buttonStyle(TactileScaleButtonStyle())

            Button {
                Haptics.toggleAction()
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

            draftActionButton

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

    /// Tap to toggle Draft mode; long-press to auto-fill all valid pencil marks.
    private var draftActionButton: some View {
        VStack(spacing: 3) {
            Image(systemName: "pencil")
                .font(.system(size: 14, weight: .medium))
            Text("Draft")
                .font(.system(size: 11, weight: .medium))
        }
        .foregroundStyle(viewModel.isDraftMode ? Color.accentColor : Color.primary)
        .frame(width: isRegularWidth ? 82 : 70, height: 44)
        .background {
            if viewModel.isDraftMode {
                Capsule()
                    .fill(Color.accentColor.opacity(0.16))
                    .transition(.scale(scale: 0.88).combined(with: .opacity))
            }
        }
        .contentShape(Capsule())
        .onTapGesture {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.8)) {
                viewModel.toggleDraftMode()
            }
        }
        .onLongPressGesture(minimumDuration: 0.35) {
            viewModel.fillAutoNotes()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Draft notes")
        .accessibilityHint("Tap to toggle draft mode, or press and hold to auto-fill valid candidates.")
        .accessibilityAddTraits(viewModel.isDraftMode ? [.isButton, .isSelected] : .isButton)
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
                        .transition(.scale(scale: 0.88).combined(with: .opacity))
                }
            }
        }
        .buttonStyle(TactileScaleButtonStyle(pressedScale: 0.94))
        .disabled(isDisabled)
    }

    // MARK: - Two-Row Liquid Glass Number Pad (1–5 / 6–9) with Long-Press Digit Lock

    private var numberPad: some View {
        let remaining = viewModel.remainingCounts
        return VStack(spacing: 12) {
            HStack(spacing: isRegularWidth ? 14 : 10) {
                ForEach(1...5, id: \.self) { digit in
                    DigitKeyButton(
                        digit: digit,
                        remaining: remaining[digit] ?? 0,
                        isDraftMode: viewModel.isDraftMode,
                        isLocked: viewModel.lockedDigit == digit,
                        isRegularWidth: isRegularWidth,
                        onTap: { viewModel.tapDigitKey(digit) },
                        onLongPress: { viewModel.toggleDigitLock(digit) }
                    )
                }
            }

            HStack(spacing: isRegularWidth ? 14 : 10) {
                ForEach(6...9, id: \.self) { digit in
                    DigitKeyButton(
                        digit: digit,
                        remaining: remaining[digit] ?? 0,
                        isDraftMode: viewModel.isDraftMode,
                        isLocked: viewModel.lockedDigit == digit,
                        isRegularWidth: isRegularWidth,
                        onTap: { viewModel.tapDigitKey(digit) },
                        onLongPress: { viewModel.toggleDigitLock(digit) }
                    )
                }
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

                if !viewModel.zenModeEnabled {
                    Text(TimeFormatter.mmss(viewModel.elapsedSeconds))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Button {
                    viewModel.togglePause()
                } label: {
                    Text("Resume")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 180, height: 46)
                        .background(Color.accentColor, in: Capsule())
                }
                .buttonStyle(TactileScaleButtonStyle())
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
                    .font(.system(size: 46))
                    .foregroundStyle(Color.accentColor)
                    .symbolEffect(.bounce, value: viewModel.isCompleted)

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

                VStack(spacing: 10) {
                    Button {
                        Haptics.buttonPress()
                        onClose()
                    } label: {
                        Text("Done")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 196, height: 46)
                            .background(Color.accentColor, in: Capsule())
                    }
                    .buttonStyle(TactileScaleButtonStyle())

                    ShareLink(item: viewModel.shareSummaryText) {
                        Label("Share Result", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 196, height: 40)
                            .background(Color.accentColor.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(TactileScaleButtonStyle())
                }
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
                    .font(.system(size: 46))
                    .foregroundStyle(.red)
                    .symbolEffect(.bounce, value: viewModel.isGameOver)

                Text("Game Over")
                    .font(.title2.weight(.bold))

                Text("You reached the 3-mistake limit.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                VStack(spacing: 10) {
                    if let onPlayAgain {
                        Button {
                            Haptics.buttonPress()
                            onPlayAgain()
                        } label: {
                            Text("New Puzzle")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(width: 190, height: 46)
                                .background(Color.accentColor, in: Capsule())
                        }
                        .buttonStyle(TactileScaleButtonStyle())
                    }

                    Button {
                        Haptics.toggleAction()
                        onClose()
                    } label: {
                        Text("Back to Home")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .frame(width: 190, height: 42)
                    }
                    .buttonStyle(TactileScaleButtonStyle())
                }
            }
            .padding(28)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 28, style: .continuous), interactive: false)
            .padding(.horizontal, 32)
        }
    }
}

/// Individual Liquid Glass digit key with subtle press physics, remaining count indicator,
/// and smooth lock badge transition.
private struct DigitKeyButton: View {
    let digit: Int
    let remaining: Int
    let isDraftMode: Bool
    let isLocked: Bool
    let isRegularWidth: Bool
    let onTap: () -> Void
    let onLongPress: () -> Void

    @State private var isPressed = false

    private var isExhausted: Bool {
        remaining == 0 && !isDraftMode
    }

    var body: some View {
        let keyWidth: CGFloat = isRegularWidth ? 72 : 60
        let keyHeight: CGFloat = isRegularWidth ? 64 : 58

        ZStack(alignment: .topTrailing) {
            VStack(spacing: 1) {
                Text("\(digit)")
                    .font(.system(size: isRegularWidth ? 25 : 23, weight: isLocked ? .semibold : .regular))
                    .foregroundStyle(isLocked ? Color.accentColor : Color.primary)

                Text(remaining > 0 ? "\(remaining)" : "")
                    .font(.system(size: 9, weight: .medium).monospacedDigit())
                    .foregroundStyle(isLocked ? Color.accentColor.opacity(0.75) : Color.secondary.opacity(0.65))
                    .frame(height: 10)
            }
            .opacity(isExhausted ? 0.25 : 1.0)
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
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .scaleEffect(isPressed ? 0.93 : 1.0)
        .animation(.spring(response: 0.2, dampingFraction: 0.72), value: isPressed)
        .animation(.spring(response: 0.24, dampingFraction: 0.78), value: isLocked)
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onTapGesture {
            guard !isExhausted else { return }
            isPressed = true
            onTap()
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(90))
                isPressed = false
            }
        }
        .onLongPressGesture(minimumDuration: 0.32, perform: {
            if !isExhausted {
                onLongPress()
            }
        }, onPressingChanged: { pressing in
            if !isExhausted {
                isPressed = pressing
            }
        })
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

            if !viewModel.zenModeEnabled {
                HStack(spacing: 6) {
                    Text(TimeFormatter.mmss(viewModel.elapsedSeconds))
                        .contentTransition(.numericText())
                        .animation(.easeInOut(duration: 0.2), value: viewModel.elapsedSeconds)

                    Text("·")

                    Text("\(viewModel.score.formatted()) pts")
                        .contentTransition(.numericText())
                        .animation(.spring(response: 0.28, dampingFraction: 0.82), value: viewModel.score)

                    if viewModel.threeMistakeLimitEnabled {
                        Text("·  \(viewModel.mistakes)/\(viewModel.maxMistakes)")
                            .foregroundStyle(viewModel.mistakes >= 2 ? .red : .secondary)
                            .contentTransition(.numericText())
                            .animation(.easeOut(duration: 0.2), value: viewModel.mistakes)
                    }
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }
        }
    }
}
