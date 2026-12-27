import ColorBook
import SwiftUI
import TradeNamesCore
import TradeNamesTable

/// Lays views out in rows, like words on a page.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.items {
                let size = size(of: subviews[index], width: bounds.width)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var items: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func size(of view: LayoutSubview, width: CGFloat) -> CGSize {
        let ideal = view.sizeThatFits(.unspecified)
        return ideal.width <= width ? ideal : view.sizeThatFits(ProposedViewSize(width: width, height: nil))
    }

    private func rows(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows = [Row()]
        for index in subviews.indices {
            let size = size(of: subviews[index], width: width)
            let needed =
                rows[rows.count - 1].items.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].items.isEmpty {
                rows.append(Row(items: [index], width: size.width, height: size.height))
            } else {
                rows[rows.count - 1].items.append(index)
                rows[rows.count - 1].width = needed
                rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
            }
        }
        return rows
    }
}

/// The letter that stands for a place on the shelf, so a color can be named aloud.
func shelfLetter(_ place: Int) -> String { String(Character(UnicodeScalar(UInt8(65 + place)))) }

/// A color on a white card, as in a printed book of colors.
struct ColorChip: View {
    @AppStorage("readOut") private var readOut = false
    let color: SeatView.Color
    let place: Int
    var caption: String?
    var isChosen = false
    var isDimmed = false

    var body: some View {
        VStack(spacing: 3) {
            Rectangle().fill(Color(color.srgb)).frame(minHeight: 44, maxHeight: .infinity)
            HStack(spacing: 4) {
                Text(shelfLetter(place)).font(.caption.weight(.bold)).foregroundStyle(Palette.faded)
                Text(caption ?? " ").font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            if readOut {
                Text(color.point.spokenDescription).font(.caption2).foregroundStyle(Palette.faded)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(6)
        .background(Palette.card)
        .overlay { Rectangle().strokeBorder(Palette.ink, lineWidth: isChosen ? 4 : 0) }
        .opacity(isDimmed ? 0.45 : 1)
        .contentShape(.rect)
    }
}

/// The nine colors in their three families.
struct ShelfView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    let view: SeatView
    var caption: (Int) -> String? = { _ in nil }
    var isChosen: (Int) -> Bool = { _ in false }
    var isDimmed: (Int) -> Bool = { _ in false }
    var chipHeight: CGFloat = 92
    var action: ((Int) -> Void)?

    var body: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            ForEach(0..<3, id: \.self) { family in
                GridRow {
                    ForEach(0..<3, id: \.self) { column in chip(family * 3 + column) }
                }
            }
        }
    }

    @ViewBuilder private func chip(_ place: Int) -> some View {
        let color = view.colors[place]
        let chip = ColorChip(
            color: color, place: place, caption: caption(place), isChosen: isChosen(place), isDimmed: isDimmed(place)
        ).frame(minHeight: sizeClass == .regular ? chipHeight * 1.6 : chipHeight)
        let spoken = ["Color \(shelfLetter(place))", color.point.spokenDescription, caption(place)].compactMap { $0 }
        if let action {
            Button {
                action(place)
            } label: {
                chip
            }
            .buttonStyle(.plain)
            .disabled(isDimmed(place))
            .accessibilityLabel(spoken.joined(separator: ", "))
            .accessibilityAddTraits(isChosen(place) ? .isSelected : [])
            .accessibilityIdentifier("shelf.\(place)")
            .lessonTarget(.color(place))
        } else {
            chip.accessibilityElement(children: .ignore).accessibilityLabel(spoken.joined(separator: ", "))
        }
    }
}

/// A trade name as it would be printed on a can.
struct TradeLabel: View {
    let text: String
    var byline: String?
    var isChosen = false
    /// Whether to grow as tall as whatever stands beside it.
    var fillsHeight = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text).font(.printed(.title3)).foregroundStyle(Palette.labelText)
                .fixedSize(horizontal: false, vertical: true)
            if let byline {
                Text(byline).font(.subheadline).foregroundStyle(Palette.labelFaded)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, maxHeight: fillsHeight ? .infinity : nil, alignment: .leading)
        .background(Palette.label)
        .overlay { Rectangle().strokeBorder(Palette.labelText, lineWidth: isChosen ? 2 : 0).padding(3) }
    }
}

struct SectionTitle: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.faded)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Real names on slips. The screen that shows them says what the last one tapped is.
struct RootSlips: View {
    let view: SeatView
    var isChosen: (Int) -> Bool = { _ in false }
    var isUsed: (Int) -> Bool = { _ in false }
    var isOwn: (Int) -> Bool = { _ in false }
    let action: (Int) -> Void

    var body: some View {
        FlowLayout {
            ForEach(view.roots.indices, id: \.self) { root in
                Button {
                    action(root)
                } label: {
                    Text(view.roots[root].root)
                        .font(.printed(.body))
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .foregroundStyle(isChosen(root) ? Palette.labelText : Palette.ink)
                        .background(isChosen(root) ? Palette.label : Palette.card)
                        .opacity(isOwn(root) || (isUsed(root) && !isChosen(root)) ? 0.5 : 1)
                }
                .buttonStyle(.plain)
                .accessibilityHint(view.roots[root].gloss)
                .accessibilityAddTraits(isChosen(root) ? .isSelected : [])
                .accessibilityIdentifier("root.\(root)")
                .lessonTarget(.root(root))
            }
        }
    }
}

/// The owner's notice for a licensed book. It must be on every screen that shows a name.
struct BookNotice: View {
    let catalog: Catalog

    var body: some View {
        if catalog.book.terms.status == .licensed {
            Text(catalog.book.terms.notice).font(.footnote).foregroundStyle(Palette.faded)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
