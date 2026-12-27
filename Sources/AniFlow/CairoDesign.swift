import SwiftUI

// Cairo's desktop interpretation of the Sleepy Builds visual system.
enum CairoDesign {
    enum Radius {
        static let window: CGFloat = 22
        static let settings: CGFloat = 16
        static let card: CGFloat = 15
        static let control: CGFloat = 10
    }
    enum Space {
        static let small: CGFloat = 7
        static let row: CGFloat = 9
        static let section: CGFloat = 16
    }
    enum TypeStyle {
        static let section = Font.system(size: 10, weight: .bold, design: .monospaced)
        static let title = Font.system(size: 28, weight: .semibold, design: .rounded)
        static let label = Font.system(size: 13, weight: .medium)
        static let caption = Font.system(size: 11)
    }
    static let hoverIn = 0.145
    static let hoverOut = 0.230
    static let selectionDuration = 0.285
    static let controlDuration = 0.180
    static let trackHeight: CGFloat = 2.25
    static let thumbSize: CGFloat = 10
}

extension ThemeStyle {
    var quietSurface: Color { foreground.opacity(isLight ? 0.045 : 0.035) }
    var selectedSurface: Color { accent.opacity(isLight ? 0.16 : 0.20) }
    var selectionEdge: Color { accent.opacity(0.52) }
    var separator: Color { foreground.opacity(0.09) }
}
