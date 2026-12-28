import SwiftUI

/// High-performance single-Canvas 9×9 Sudoku board.
/// Renders all 81 cell highlights, grid lines, digits, draft notes, and hint ring
/// in a single GPU-accelerated pass with one tap gesture and on-demand VoiceOver children.
struct SudokuBoardView: View {
    let cells: [SudokuCell]
    let selectedIndex: Int?
    let recentlyClearedIndices: Set<Int>
    let clearEvent: ClearCelebrationEvent?
    let hintedIndex: Int?
    let highlightMistakes: Bool
    let isPaused: Bool
    let onSelect: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shakeIndex: Int?
    @State private var shakeOffset: CGFloat = 0
    @State private var shakeTask: Task<Void, Never>?

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cellSize = side / 9.0

            ZStack {
                AppPalette.boardSurface

                Canvas(opaque: false, colorMode: .nonLinear, rendersAsynchronously: false) { context, size in
                    drawBoard(in: &context, side: size.width, cellSize: size.width / 9.0)
                }
                .frame(width: side, height: side)
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                BoardCelebrationBurstView(event: clearEvent)
                    .frame(width: side, height: side)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(AppPalette.boxDivider.opacity(0.42), lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.045), radius: 12, x: 0, y: 4)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .gesture(
                SpatialTapGesture()
                    .onEnded { value in
                        guard cellSize > 0 else { return }
                        let col = min(8, max(0, Int(value.location.x / cellSize)))
                        let row = min(8, max(0, Int(value.location.y / cellSize)))
                        onSelect(row * 9 + col)
                    }
            )
            .accessibilityElement(children: .contain)
            .accessibilityChildren {
                VStack(spacing: 0) {
                    ForEach(0..<9, id: \.self) { row in
                        HStack(spacing: 0) {
                            ForEach(0..<9, id: \.self) { col in
                                let idx = row * 9 + col
                                let cell = cells[idx]
                                Color.clear
                                    .frame(width: cellSize, height: cellSize)
                                    .accessibilityLabel(accessibilityLabel(for: cell, row: row, col: col))
                                    .accessibilityAddTraits(idx == selectedIndex ? [.isButton, .isSelected] : .isButton)
                                    .accessibilityAction { onSelect(idx) }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .onChange(of: selectedConflictToken) { _, newToken in
            guard let idx = newToken, !reduceMotion else { return }
            triggerMicroShake(at: idx)
        }
    }

    /// Fires when the currently selected cell enters a conflict state.
    private var selectedConflictToken: Int? {
        guard highlightMistakes,
              !isPaused,
              let idx = selectedIndex,
              cells.indices.contains(idx),
              cells[idx].isConflict else { return nil }
        return idx
    }

    private func triggerMicroShake(at idx: Int) {
        shakeTask?.cancel()
        shakeIndex = idx
        withAnimation(.easeInOut(duration: 0.05)) { shakeOffset = -4.0 }
        shakeTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.05)) { shakeOffset = 3.5 }
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.05)) { shakeOffset = -2.0 }
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.14, dampingFraction: 0.72)) { shakeOffset = 0 }
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            if shakeIndex == idx { shakeIndex = nil }
        }
    }

    private func drawBoard(in context: inout GraphicsContext, side: CGFloat, cellSize: CGFloat) {
        let selectedCell: SudokuCell? = {
            guard let selectedIndex, cells.indices.contains(selectedIndex) else { return nil }
            return cells[selectedIndex]
        }()
        let selRow = selectedCell?.row
        let selCol = selectedCell?.col
        let selBox = selectedCell?.box
        let selVal = selectedCell?.value

        // 1. Cell background fills
        if !isPaused {
            for idx in 0..<81 {
                let cell = cells[idx]
                let row = idx / 9
                let col = idx % 9
                let isSelected = idx == selectedIndex
                let isConflict = highlightMistakes && cell.isConflict
                let isCleared = recentlyClearedIndices.contains(idx)
                let isSameDigit = selVal != nil && cell.value == selVal
                let isPeer = !isSelected && (row == selRow || col == selCol || cell.box == selBox)

                let fill: Color?
                if isCleared {
                    fill = AppPalette.cellClearPulseTint
                } else if isSelected {
                    fill = isConflict ? AppPalette.cellConflictTint : AppPalette.cellSelectedTint
                } else if isConflict {
                    fill = AppPalette.cellConflictTint
                } else if isSameDigit {
                    fill = AppPalette.cellSameDigitTint
                } else if isPeer {
                    fill = AppPalette.cellPeerTint
                } else {
                    fill = nil
                }

                if let fill {
                    let rect = CGRect(
                        x: CGFloat(col) * cellSize,
                        y: CGFloat(row) * cellSize,
                        width: cellSize,
                        height: cellSize
                    )
                    context.fill(Path(rect), with: .color(fill))
                }
            }
        }

        // 2. Grid hairlines and 3×3 box dividers
        var thinPath = Path()
        for i in 1..<9 where i % 3 != 0 {
            let offset = CGFloat(i) * cellSize
            thinPath.move(to: CGPoint(x: offset, y: 0))
            thinPath.addLine(to: CGPoint(x: offset, y: side))
            thinPath.move(to: CGPoint(x: 0, y: offset))
            thinPath.addLine(to: CGPoint(x: side, y: offset))
        }
        context.stroke(thinPath, with: .color(AppPalette.hairline), lineWidth: 0.6)

        var boldPath = Path()
        for i in [3, 6] {
            let offset = CGFloat(i) * cellSize
            boldPath.move(to: CGPoint(x: offset, y: 0))
            boldPath.addLine(to: CGPoint(x: offset, y: side))
            boldPath.move(to: CGPoint(x: 0, y: offset))
            boldPath.addLine(to: CGPoint(x: side, y: offset))
        }
        context.stroke(boldPath, with: .color(AppPalette.boxDivider), lineWidth: 1.25)

        guard !isPaused else { return }

        // 3. Hinted cell ring
        if let hintIdx = hintedIndex, (0..<81).contains(hintIdx) {
            let row = hintIdx / 9
            let col = hintIdx % 9
            let rect = CGRect(
                x: CGFloat(col) * cellSize + 2,
                y: CGFloat(row) * cellSize + 2,
                width: cellSize - 4,
                height: cellSize - 4
            )
            context.stroke(
                Path(roundedRect: rect, cornerRadius: 5),
                with: .color(Color.accentColor),
                lineWidth: 2
            )
        }

        // 4. Digits and 3×3 draft notes — pre-resolve glyph text once per frame (max 36 vs up to 729)
        let digitSize = cellSize * 0.54
        let noteSize = max(8, cellSize * 0.22)
        let noteStep = (cellSize - 4) / 3.0

        let givenFont = Font.system(size: digitSize, weight: .regular)
        let userFont = Font.system(size: digitSize, weight: .medium)
        let noteFont = Font.system(size: noteSize, weight: .medium)

        let givenGlyphs: [GraphicsContext.ResolvedText] = (1...9).map {
            context.resolve(Text("\($0)").font(givenFont).foregroundStyle(.primary))
        }
        let userGlyphs: [GraphicsContext.ResolvedText] = (1...9).map {
            context.resolve(Text("\($0)").font(userFont).foregroundStyle(Color.accentColor))
        }
        let conflictGlyphs: [GraphicsContext.ResolvedText] = (1...9).map {
            context.resolve(Text("\($0)").font(userFont).foregroundStyle(.red))
        }
        let noteGlyphs: [GraphicsContext.ResolvedText] = (1...9).map {
            context.resolve(Text("\($0)").font(noteFont).foregroundStyle(.secondary))
        }

        for idx in 0..<81 {
            let cell = cells[idx]
            let row = idx / 9
            let col = idx % 9
            let x0 = CGFloat(col) * cellSize
            let y0 = CGFloat(row) * cellSize

            if let value = cell.value, (1...9).contains(value) {
                let isConflict = highlightMistakes && cell.isConflict
                let resolved = isConflict
                    ? conflictGlyphs[value - 1]
                    : (cell.isGiven ? givenGlyphs[value - 1] : userGlyphs[value - 1])
                let dx = (idx == shakeIndex) ? shakeOffset : 0
                context.draw(
                    resolved,
                    at: CGPoint(x: x0 + cellSize * 0.5 + dx, y: y0 + cellSize * 0.5),
                    anchor: .center
                )
            } else if !cell.notes.isEmpty {
                for digit in cell.notes where (1...9).contains(digit) {
                    let nr = (digit - 1) / 3
                    let nc = (digit - 1) % 3
                    let nx = x0 + 2 + (CGFloat(nc) + 0.5) * noteStep
                    let ny = y0 + 2 + (CGFloat(nr) + 0.5) * noteStep
                    context.draw(noteGlyphs[digit - 1], at: CGPoint(x: nx, y: ny), anchor: .center)
                }
            }
        }
    }

    private func accessibilityLabel(for cell: SudokuCell, row: Int, col: Int) -> String {
        let coord = String(localized: "Row \(row + 1), Column \(col + 1)")
        if isPaused { return String(localized: "\(coord), hidden while paused") }
        if let value = cell.value {
            if cell.isGiven { return String(localized: "\(coord), given \(value)") }
            let conflict = highlightMistakes && cell.isConflict
            return conflict ? String(localized: "\(coord), \(value), conflict") : "\(coord), \(value)"
        }
        if !cell.notes.isEmpty {
            let list = cell.notes.sorted().map(String.init).joined(separator: ", ")
            return String(localized: "\(coord), empty, notes \(list)")
        }
        return String(localized: "\(coord), empty")
    }
}
