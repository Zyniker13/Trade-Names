import ColorBook
import SwiftUI

/// The board is a neutral gray, and nothing on it has a hue except the colors in play.
enum Palette {
    static let board = Color(white: 0.875)
    static let well = Color(white: 0.80)
    static let card = Color.white
    static let ink = Color(white: 0.11)
    static let faded = Color(white: 0.33)
    static let label = Color(white: 0.12)
    static let labelText = Color(white: 0.98)
    static let labelFaded = Color(white: 0.76)
}

extension Color {
    init(_ color: SRGB) {
        self.init(
            .sRGB, red: Double(color.red) / 255, green: Double(color.green) / 255, blue: Double(color.blue) / 255)
    }
}

extension Font {
    /// The face of printed names, real and invented.
    static func printed(_ style: Font.TextStyle) -> Font { .system(style, design: .serif, weight: .bold) }
}

/// The main button on a screen.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 16)
            .foregroundStyle(isEnabled ? Palette.labelText : Palette.faded)
            .background(isEnabled ? Palette.label : Palette.well, in: .rect(cornerRadius: 6))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 16)
            .background(Palette.card, in: .rect(cornerRadius: 6))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}
