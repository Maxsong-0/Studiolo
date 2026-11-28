// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import SwiftUI

// The terminal on the glass (T-252). No black box (ADR-047, 24): the drawer is frosted glass like the rest, the text
// the glass's own ink. Unlike a card's fill, its frost does not go away when the slider is at fully clear (user
// 2026-11-27): compiler errors and diffs are read here, over whatever the photo has behind them.

/// A colour as the terminal takes it. Its channels are r, g and b, so nothing here reads as one of the window's own
/// named colours, which a source check keeps to `Look`.
struct TerminalRGB: Equatable, Sendable {
    let r, g, b: UInt8

    init(_ hex: UInt32) {
        r = UInt8((hex >> 16) & 0xFF)
        g = UInt8((hex >> 8) & 0xFF)
        b = UInt8(hex & 0xFF)
    }

    /// WCAG's relative luminance.
    var luminance: Double {
        func linear(_ channel: UInt8) -> Double {
            let value = Double(channel) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    /// WCAG's contrast ratio between two colours.
    func contrast(with other: TerminalRGB) -> Double {
        let (light, dark) = luminance > other.luminance ? (luminance, other.luminance) : (other.luminance, luminance)
        return (light + 0.05) / (dark + 0.05)
    }

    /// This, laid over `under` at `opacity`.
    func over(_ under: TerminalRGB, opacity: Double) -> TerminalRGB {
        func mix(_ top: UInt8, _ bottom: UInt8) -> UInt32 { UInt32((opacity * Double(top) + (1 - opacity) * Double(bottom)).rounded()) }
        return TerminalRGB(mix(r, under.r) << 16 | mix(g, under.g) << 8 | mix(b, under.b))
    }

    var color: Color { Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255) }
}

/// What the terminal draws with, on light glass or on dark.
struct TerminalColors: Equatable, Sendable {
    let foreground: TerminalRGB
    /// The sixteen colours programs ask for: black, red, green, yellow, blue, magenta, cyan, white, then the bright ones.
    let ansi: [TerminalRGB]
    /// White frost on light glass, black on dark: what is under the text, before its opacity.
    let frost: TerminalRGB

    /// Darker hues on light glass. White and bright white are greys there: white text would not show.
    static let light = TerminalColors(
        foreground: TerminalRGB(0x0B0B0F),
        ansi: ([
            0x1D1D20, 0xA31515, 0x1E6B23, 0x7A5300, 0x1F4FBF, 0x8A2A9E, 0x0B6670, 0x5C5C64,
            0x55555C, 0xAE1A1A, 0x156A27, 0x7F5700, 0x2250CC, 0x922CA6, 0x086A75, 0x6B6B73,
        ] as [UInt32]).map { TerminalRGB($0) },
        frost: TerminalRGB(0xFFFFFF))

    /// Lighter hues on dark glass. Black is the frost's own colour there, as in any dark terminal.
    static let dark = TerminalColors(
        foreground: TerminalRGB(0xFFFFFF),
        ansi: ([
            0x1C1C22, 0xFF8A80, 0x7EE08F, 0xF5D46B, 0x8CB8FF, 0xE7A2F5, 0x7FE0E8, 0xE6E6EA,
            0xA9A9B3, 0xFFA49C, 0x9CEBAA, 0xFFE08A, 0xA8C9FF, 0xEFB8FA, 0x9CEBF0, 0xFFFFFF,
        ] as [UInt32]).map { TerminalRGB($0) },
        frost: TerminalRGB(0x000000))

    /// The lightest what is under white text may be, and the darkest under black, 0 to 1: where the colours above still
    /// read (7:1 for plain text, 4.5:1 for the colours; `TerminalLookTests`).
    static let lightestUnderWhite = 0.25
    static let darkestUnderBlack = 0.86

    /// How thick the frost is: as thick as a card's fill at the slider's 82 % and below (`Look.strength` 1), no thinner
    /// than its least when the glass is fully clear, and as much thicker as the text needs over what is behind it
    /// (`Look.backdropLightness`, measured off the window). That is always on the text's own side of the middle, so it
    /// never takes so much as to be a box (ADR-047, 24).
    static func frostOpacity(isDark: Bool, strength: Double, over lightness: Double) -> Double {
        let (least, most) = isDark ? (0.40, 0.55) : (0.42, 0.62)
        let asked = least + (most - least) * min(1, max(0, strength))
        // What is left of the backdrop through the frost, brought to the bound: lightness * (1 - opacity) = the lightest
        // under white, and the same from white down under black. Nothing to bring down from 0, nor up from 1.
        let needed = isDark
            ? (lightness > 0 ? 1 - lightestUnderWhite / lightness : 0)
            : (lightness < 1 ? 1 - (1 - darkestUnderBlack) / (1 - lightness) : 0)
        return max(asked, needed)
    }
}

extension Look {
    var terminalColors: TerminalColors { isDark ? .dark : .light }

    /// The drawer's fill, under the tabs and the terminal's text.
    var terminalFrost: Color { terminalColors.frost.color.opacity(terminalFrostOpacity) }
    var terminalFrostOpacity: Double {
        TerminalColors.frostOpacity(isDark: isDark, strength: strength, over: backdropLightness)
    }
}
