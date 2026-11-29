// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import Foundation
import Testing

/// The terminal's frost and colours (T-252): legible over the photo however clear the glass is, with no black box.
@MainActor
struct TerminalLookTests {
    /// On defaults of its own, gone once the look has been made.
    private func look(_ photo: Look.Photo, _ appearance: Look.Appearance, _ transparency: Double) -> Look {
        let name = "TerminalLookTests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        let look = Look(defaults: defaults)
        look.photo = photo
        look.appearance = appearance
        look.transparency = transparency
        defaults.removePersistentDomain(forName: name)
        return look
    }

    /// Every look the window can have: each photo, as it is and with the glass tinted either way, from solid to clear,
    /// and with Increase Contrast on.
    private func everyLook(_ body: (Look, String) -> Void) {
        let name = "TerminalLookTests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        let look = Look(defaults: defaults)
        for photo in Look.Photo.allCases {
            for appearance in Look.Appearance.allCases {
                for transparency in [0, 25, 50, 70, 82, 85, 88, 91, 93, 94, 95, 97, 100] as [Double] {
                    for contrast in [false, true] {
                        look.photo = photo
                        look.appearance = appearance
                        look.transparency = transparency
                        look.increasedContrast = contrast
                        body(look, "\(photo) \(appearance) \(transparency) contrast \(contrast)")
                    }
                }
            }
        }
        defaults.removePersistentDomain(forName: name)
    }

    /// The text a terminal is read by: WCAG's 7:1 for the ordinary text, 4.5:1 for colours, 3:1 for the greys meant
    /// to be dim. Black on dark glass is the frost's own colour and need not show.
    private func least(_ index: Int, isDark: Bool) -> Double? {
        if isDark { return index == 0 ? nil : index == 8 ? 3 : 4.5 }
        return [7, 8, 15].contains(index) ? 3 : 4.5
    }

    /// What is under the text: the frost over what is behind the drawer, as light as it was measured to be.
    private func base(_ look: Look) -> TerminalRGB {
        let grey = UInt32((look.backdropLightness * 255).rounded())
        return look.terminalColors.frost.over(TerminalRGB(grey << 16 | grey << 8 | grey), opacity: look.terminalFrostOpacity)
    }

    @Test func textIsReadableHoweverClearTheGlass() {
        everyLook { look, place in
            let base = base(look)
            #expect(look.terminalColors.foreground.contrast(with: base) >= 7, "\(place)")
            for (index, colour) in look.terminalColors.ansi.enumerated() {
                guard let least = least(index, isDark: look.isDark) else { continue }
                #expect(colour.contrast(with: base) >= least, "colour \(index), \(place)")
            }
        }
    }

    /// Frosted glass, never a box (ADR-047, 24): what is behind it always comes through.
    @Test func theFrostIsNeverABox() {
        everyLook { look, place in
            #expect(look.terminalFrostOpacity <= 0.75, "\(place)")
            #expect(look.terminalFrostOpacity >= (look.isDark ? 0.40 : 0.42), "\(place)")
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

    /// Where what is behind already leaves the text readable, the frost is as thick as a card's fill for the slider, and
    /// never thinner than its least.
    @Test func theFrostFollowsTheSliderBetweenItsBounds() {
        func frost(_ isDark: Bool, _ strength: Double) -> Double {
            TerminalColors.frostOpacity(isDark: isDark, strength: strength, over: isDark ? 0.1 : 0.95)
        }
        #expect(frost(false, 0) == 0.42)
        #expect(frost(true, 0) == 0.40)
        #expect(frost(false, 1) == 0.62)
        #expect(frost(true, 1) == 0.55)
        for isDark in [false, true] {
            #expect(frost(isDark, -1) == frost(isDark, 0))
            #expect(frost(isDark, 2) == frost(isDark, 1))
        }
    }

    /// Over something lighter than white text can stand, or darker than black can, as thick as brings it there.
    @Test func theFrostIsAsThickAsTheTextNeeds() {
        func frost(_ isDark: Bool, _ lightness: Double) -> Double {
            TerminalColors.frostOpacity(isDark: isDark, strength: 0, over: lightness)
        }
        #expect(abs(frost(true, 0.5) - 0.5) < 1e-9)
        #expect(abs(0.49 * (1 - frost(true, 0.49)) - 0.25) < 1e-9)
        #expect(abs(1 - 0.5 * (1 - frost(false, 0.5)) - 0.86) < 1e-9)
        #expect(abs(1 - 0.37 * (1 - frost(false, 0.63)) - 0.86) < 1e-9)
        // All the way to black behind white text, or white behind black: nothing more is needed. Nor of what is no
        // lightness at all.
        for lightness in [0, -0.1, -Double.infinity, .nan] { #expect(frost(true, lightness) == 0.40) }
        for lightness in [1, 1.1, Double.infinity, .nan] { #expect(frost(false, lightness) == 0.42) }
    }

    /// The terminal goes with the window's text, not with the glass's tint (T-254): light glass that is nearly clear over
    /// a dark photo has white text on it, and so has the terminal.
    @Test func theLookPicksTheSide() {
        #expect(look(.coast, .auto, 97).terminalColors == .dark)
        #expect(look(.forest, .auto, 97).terminalColors == .light)
        #expect(look(.coast, .light, 97).terminalColors == .dark)
        #expect(look(.coast, .light, 50).terminalColors == .light)
        #expect(look(.forest, .dark, 97).terminalColors == .light)
        #expect(look(.forest, .dark, 50).terminalColors == .dark)
    }

    /// Over what is behind the drawer with the glass's tint on it, not over the photo alone.
    @Test func theLookFrostsWhatIsBehindTheDrawer() {
        let window = look(.window, .auto, 97)
        #expect(window.backdropLightness < window.photo.lightness)
        #expect(abs(window.backdropLightness * (1 - window.terminalFrostOpacity) - TerminalColors.lightestUnderWhite) < 1e-9)
        let forest = look(.forest, .auto, 100)
        #expect(abs(1 - (1 - forest.backdropLightness) * (1 - forest.terminalFrostOpacity) - TerminalColors.darkestUnderBlack) < 1e-9)
        // The slider's own part: at 82 % and below, as a card's fill.
        #expect(look(.rings, .auto, 82).terminalFrostOpacity == 0.55)
        #expect(look(.dunes, .auto, 82).terminalFrostOpacity == 0.62)
    }

    @Test func coloursMixAndCompare() {
        #expect(abs(TerminalRGB(0xFFFFFF).contrast(with: TerminalRGB(0x000000)) - 21) < 1e-9)
        #expect(TerminalRGB(0x123456).contrast(with: TerminalRGB(0x123456)) == 1)
        #expect(TerminalRGB(0xFFFFFF).over(TerminalRGB(0x000000), opacity: 0.5) == TerminalRGB(0x808080))
        #expect(TerminalRGB(0x000000).over(TerminalRGB(0xDCDCDC), opacity: 1) == TerminalRGB(0x000000))
        #expect(TerminalRGB(0x000000).over(TerminalRGB(0xDCDCDC), opacity: 0) == TerminalRGB(0xDCDCDC))
        let colour = TerminalRGB(0xA31515)
        #expect(colour.r == 0xA3 && colour.g == 0x15 && colour.b == 0x15)
    }
}
