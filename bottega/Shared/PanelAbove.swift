// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import SwiftUI

extension View {
    /// `panel` over what is above this view: its bottom just over this view's top, at the trailing end, and no taller
    /// than `room`, which is what there is above.
    func panelAbove<Panel: View>(room: Double, @ViewBuilder panel: () -> Panel) -> some View {
        overlay(alignment: .top) {
            // A line along the top for it to stand on. An alignment guide that lifts the panel by its own height does
            // not come through the overlay: the panel hung down over the drawer's buttons, and its own were cut off at
            // the window's end (T-252).
            Color.clear
                .frame(height: 0)
                .overlay(alignment: .bottomTrailing) {
                    panel()
                        .padding(EdgeInsets(top: PanelAbove.gap, leading: 0, bottom: PanelAbove.gap, trailing: PanelAbove.inset))
                        .frame(height: room, alignment: .bottomTrailing)
                }
        }
    }
}

enum PanelAbove {
    /// Between the panel and what it stands on, and between it and the end of its room.
    static let gap = 6.0
    /// From the trailing end.
    static let inset = 8.0
}

/// As tall as what it holds, up to `most`, and shorter where there is less room. `fixedSize` holds it to what is in it
/// too, but takes no heed of the room: what came after it in the panel went past the end.
struct HugsUpTo: Layout {
    let most: Double
    /// Enough of a line or two to scroll by.
    static let least = 44.0

    /// `room` nil: as much as it wants.
    static func height(of ideal: Double, most: Double, room: Double?) -> Double {
        let wanted = min(ideal, most)
        guard let room else { return wanted }
        return min(wanted, max(room, least))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let held = subviews.first else { return .zero }
        let ideal = held.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        let height = Self.height(of: Double(ideal.height), most: most, room: proposal.height.map { Double($0) })
        return CGSize(width: ideal.width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
