import SwiftUI

/// Gamut's colors, taken from the app icon: a night-blue ground and the hues of the gamut.
enum Brand {
    static let sky = Color(hex: 0x7DD3FC)
    static let lavender = Color(hex: 0xC4B5FD)
    static let amber = Color(hex: 0xFCD34D)
    static let nightTop = Color(hex: 0x1B1B2E)
    static let nightBottom = Color(hex: 0x09090F)

    /// The icon's gradient, left to right.
    static let spectrum = LinearGradient(
        colors: [sky, lavender, amber], startPoint: .leading, endPoint: .trailing)
    static let night = LinearGradient(
        colors: [nightTop, nightBottom], startPoint: .top, endPoint: .bottom)
}
