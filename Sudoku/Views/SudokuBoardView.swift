import SwiftUI

struct SudokuBoardView: View {
    let cells: [SudokuCell]
    let selectedIndex: Int?
    let recentlyClearedIndices: Set<Int>
    let hintedIndex: Int?
    let highlightMistakes: Bool
    let isPaused: Bool
    let onSelect: (Int) -> Void

    var body: some View {
        let selectedCell: SudokuCell? = {
            guard let selectedIndex, cells.indices.contains(selectedIndex) else { return nil }
            return cells[selectedIndex]
        }()
        let selRow = selectedCell?.row
        let selCol = selectedCell?.col
        let selBox = selectedCell?.box
        let selVal = selectedCell?.value

        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cellSize = side / 9.0

            ZStack {
                AppPalette.boardSurface

                VStack(spacing: 0) {
                    ForEach(0..<9, id: \.self) { row in
                        HStack(spacing: 0) {
                            ForEach(0..<9, id: \.self) { col in
                                let idx = row * 9 + col
                                let cell = cells[idx]
                                let isSelected = idx == selectedIndex
                                let isSameDigit = !isPaused && selVal != nil && cell.value == selVal
                                let isPeer = !isPaused && !isSelected && (row == selRow || col == selCol || cell.box == selBox)
                                let isCleared = !isPaused && recentlyClearedIndices.contains(idx)
                                let isHinted = !isPaused && idx == hintedIndex

                                SudokuCellView(
                                    value: cell.value,
                                    notes: cell.notes,
                                    isGiven: cell.isGiven,
                                    isConflict: highlightMistakes && cell.isConflict,
                                    isSelected: isSelected,
                                    isSameDigit: isSameDigit,
                                    isPeer: isPeer,
                                    isCleared: isCleared,
                                    isHinted: isHinted,
                                    isPaused: isPaused,
                                    cellSize: cellSize
                                )
                                .equatable()
                                .frame(width: cellSize, height: cellSize)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    onSelect(idx)
                                }
                            }
                        }
                    }
                }

                gridLines(side: side, cellSize: cellSize)
                    .allowsHitTesting(false)
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(AppPalette.boxDivider.opacity(0.45), lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.04), radius: 10, x: 0, y: 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(.easeOut(duration: 0.25), value: recentlyClearedIndices)
    }

    private func gridLines(side: CGFloat, cellSize: CGFloat) -> some View {
        Canvas { context, _ in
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
        }
    }
}

/// Equatable cell leaf view so SwiftUI skips diffing unchanged cells on every tap or entry.
private struct SudokuCellView: View, Equatable {
    let value: Int?
    let notes: Set<Int>
    let isGiven: Bool
    let isConflict: Bool
    let isSelected: Bool
    let isSameDigit: Bool
    let isPeer: Bool
    let isCleared: Bool
    let isHinted: Bool
    let isPaused: Bool
    let cellSize: CGFloat

    private var backgroundColor: Color {
        if isPaused { return .clear }
        if isCleared { return AppPalette.cellClearPulseTint }
        if isSelected {
            return isConflict ? AppPalette.cellConflictTint : AppPalette.cellSelectedTint
        }
        if isConflict { return AppPalette.cellConflictTint }
        if isSameDigit { return AppPalette.cellSameDigitTint }
        if isPeer { return AppPalette.cellPeerTint }
        return .clear
    }

    private var textColor: Color {
        if isConflict { return .red }
        return isGiven ? .primary : .accentColor
    }

    var body: some View {
        ZStack {
            backgroundColor

            if isHinted {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    .padding(1.5)
            }

            if !isPaused {
                if let value {
                    Text("\(value)")
                        .font(.system(size: cellSize * 0.54, weight: isGiven ? .regular : .medium))
                        .foregroundStyle(textColor)
                } else if !notes.isEmpty {
                    notesGrid
                }
            }
        }
    }

    private var notesGrid: some View {
        let noteFontSize = max(8, cellSize * 0.22)
        return VStack(spacing: 0) {
            ForEach(0..<3, id: \.self) { r in
                HStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { c in
                        let digit = r * 3 + c + 1
                        Text(notes.contains(digit) ? "\(digit)" : "")
                            .font(.system(size: noteFontSize, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
        .padding(2)
    }
}
