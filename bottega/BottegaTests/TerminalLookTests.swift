// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import Foundation
import Testing

/// The terminal's frost and colours (T-252): legible over the photo however clear the glass is, with no black box.
@MainActor
struct TerminalLookTests {
    /// What a blurred photo of each tone tends to be behind the drawer, and the tone of the photo under glass that is
    /// against it. Two screenshots per tone checked them (vault T-252 plan, section 10).
    private struct Backdrop {
        let isDark: Bool
        let isAgainstThePhoto: Bool
        let colour: TerminalRGB
    }

    private let backdrops = [
        Backdrop(isDark: false, isAgainstThePhoto: false, colour: TerminalRGB(0xBFBFBF)),
        Backdrop(isDark: true, isAgainstThePhoto: false, colour: TerminalRGB(0x404040)),
        Backdrop(isDark: false, isAgainstThePhoto: true, colour: TerminalRGB(0x262626)),
        Backdrop(isDark: true, isAgainstThePhoto: true, colour: TerminalRGB(0xDCDCDC)),
    ]

    /// The text a terminal is read by: WCAG's 7:1 for the ordinary text, 4.5:1 for colours, 3:1 for the greys meant
    /// to be dim. Black on dark glass is the frost's own colour and need not show.
    private func least(_ index: Int, isDark: Bool) -> Double? {
        if isDark { return index == 0 ? nil : index == 8 ? 3 : 4.5 }
        return [7, 8, 15].contains(index) ? 3 : 4.5
    }

    private func base(_ backdrop: Backdrop, strength: Double) -> TerminalRGB {
        let colors: TerminalColors = backdrop.isDark ? .dark : .light
        let opacity = TerminalColors.frostOpacity(
            isDark: backdrop.isDark, strength: strength, isAgainstThePhoto: backdrop.isAgainstThePhoto)
        return colors.frost.over(backdrop.colour, opacity: opacity)
    }

    @Test func textIsReadableHoweverClearTheGlass() {
        for backdrop in backdrops {
            let colors: TerminalColors = backdrop.isDark ? .dark : .light
            for strength in [0, 0.5, 1] {
                let base = base(backdrop, strength: strength)
                let place = "dark \(backdrop.isDark), against \(backdrop.isAgainstThePhoto), strength \(strength)"
                #expect(colors.foreground.contrast(with: base) >= 7, "\(place)")
                for (index, colour) in colors.ansi.enumerated() {
                    guard let least = least(index, isDark: backdrop.isDark) else { continue }
                    #expect(colour.contrast(with: base) >= least, "colour \(index), \(place)")
                }
            }
        }
    }

    @Test func sixteenColoursEachSide() {
        #expect(TerminalColors.light.ansi.count == 16)
        #expect(TerminalColors.dark.ansi.count == 16)
        // White text vanishes on light glass: neither of the whites is white there.
        #expect(TerminalColors.light.ansi[7] != TerminalRGB(0xFFFFFF))
        #expect(TerminalColors.light.ansi[15] != TerminalRGB(0xFFFFFF))
        #expect(TerminalColors.light.frost == TerminalRGB(0xFFFFFF))
        #expect(TerminalColors.dark.frost == TerminalRGB(0x000000))
    }

    /// The user's answer, 2026-11-27: at fully clear the drawer keeps a thin frost, where everything else has none.
    @Test func frostHasAFloor() {
        #expect(TerminalColors.frostOpacity(isDark: false, strength: 0, isAgainstThePhoto: false) == 0.42)
        #expect(TerminalColors.frostOpacity(isDark: true, strength: 0, isAgainstThePhoto: false) == 0.40)
        #expect(TerminalColors.frostOpacity(isDark: false, strength: 1, isAgainstThePhoto: false) == 0.62)
        #expect(TerminalColors.frostOpacity(isDark: true, strength: 1, isAgainstThePhoto: false) == 0.55)
        for isDark in [false, true] {
            #expect(TerminalColors.frostOpacity(isDark: isDark, strength: 0, isAgainstThePhoto: true) == 0.83)
            #expect(TerminalColors.frostOpacity(isDark: isDark, strength: 1, isAgainstThePhoto: true) == 0.9)
            // Out of range is the end it is past.
            #expect(
                TerminalColors.frostOpacity(isDark: isDark, strength: -1, isAgainstThePhoto: false)
                    == TerminalColors.frostOpacity(isDark: isDark, strength: 0, isAgainstThePhoto: false))
            #expect(
                TerminalColors.frostOpacity(isDark: isDark, strength: 2, isAgainstThePhoto: false)
                    == TerminalColors.frostOpacity(isDark: isDark, strength: 1, isAgainstThePhoto: false))
        }
    }

    @Test func theLookPicksTheSideAndTheFrost() {
        let name = "TerminalLookTests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        let look = Look(defaults: defaults)
        look.photo = .coast
        look.appearance = .auto
        #expect(look.terminalColors == .dark)
        #expect(!look.isAgainstThePhoto)
        look.photo = .forest
        #expect(look.terminalColors == .light)
        #expect(!look.isAgainstThePhoto)
        look.appearance = .dark
        #expect(look.terminalColors == .dark)
        #expect(look.isAgainstThePhoto)
        look.photo = .coast
        look.appearance = .light
        #expect(look.terminalColors == .light)
        #expect(look.isAgainstThePhoto)
    }

    @Test func coloursMixAndCompare() {
        #expect(abs(TerminalRGB(0xFFFFFF).contrast(with: TerminalRGB(0x000000)) - 21) < 1e-9)
        #expect(TerminalRGB(0x123456).contrast(with: TerminalRGB(0x123456)) == 1)
        #expect(TerminalRGB(0xFFFFFF).over(TerminalRGB(0x000000), opacity: 0.5) == TerminalRGB(0x808080))
        #expect(TerminalRGB(0x000000).over(TerminalRGB(0xDCDCDC), opacity: 1) == TerminalRGB(0x000000))
        #expect(TerminalRGB(0x000000).over(TerminalRGB(0xDCDCDC), opacity: 0) == TerminalRGB(0xDCDCDC))
        let colour = TerminalRGB(0xA31515)
        #expect(colour.red == 0xA3 && colour.green == 0x15 && colour.blue == 0x15)
    }
}
