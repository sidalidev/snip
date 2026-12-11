import AppKit
import SwiftUI

extension Color {
    static let bruyere = Color.dynamic(light: 0x8E4F8F, dark: 0xD9A6D6)
    static let onBruyere = Color.dynamic(light: 0xFFFFFF, dark: 0x12201A)
    static let snipBackground = Color.dynamic(light: 0xFBF7EF, dark: 0x12201A)
    static let card = Color.dynamic(light: 0xFFFFFF, dark: 0x1C2E26)
    static let secondaryText = Color.dynamic(light: 0x4A5A4F, dark: 0x9FB3A8)

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light)
        })
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

enum Radius {
    static let card: CGFloat = 22
    static let button: CGFloat = 14
}

/// The one filled button of a screen.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .foregroundStyle(Color.onBruyere)
            .background(Color.bruyere.opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4),
                        in: RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
    }
}

/// Everything else: a soft tinted pill.
struct QuietButtonStyle: ButtonStyle {
    var active = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(active ? Color.onBruyere : Color.bruyere)
            .background((active ? Color.bruyere : Color.bruyere.opacity(configuration.isPressed ? 0.2 : 0.12)),
                        in: RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
    }
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .background(Color.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}
