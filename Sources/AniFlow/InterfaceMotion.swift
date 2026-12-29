import SwiftUI

// Reveal from the toolbar corner without scaling the page's text.
private struct ApertureShape: Shape {
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    func path(in rect: CGRect) -> Path {
        let radius = hypot(rect.width, rect.height) * max(0, min(1, progress))
        return Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2))
    }
}
private struct ApertureReveal: ViewModifier, Animatable {
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    func body(content: Content) -> some View {
        content.clipShape(ApertureShape(progress: progress))
    }
}
extension AnyTransition {
    static var toolbarAperture: AnyTransition {
        .modifier(active: ApertureReveal(progress: 0), identity: ApertureReveal(progress: 1))
            .combined(with: .opacity)
    }
}

// Animate a single composited light layer. It is removed entirely when paused.
struct AmbientLight: View {
    let color: Color
    let intensity: Double
    var minimumInterval: Double? = nil
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var epoch = Date()
    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: minimumInterval, paused: reduced)) { timeline in
                let t = timeline.date.timeIntervalSince(epoch)
                let phase = (1 - cos(t * .pi / 9)) / 2
                RadialGradient(colors: [color.opacity(intensity), color.opacity(intensity * 0.32), .clear],
                               center: .center, startRadius: 0,
                               endRadius: max(180, geo.size.width * 0.36))
                    .frame(width: geo.size.width, height: geo.size.height)
                    .offset(x: geo.size.width * (0.28 + phase * 0.16),
                            y: geo.size.height * (-0.42 + phase * 0.12))
            }
        }.clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
}

// Native scroll views retain system momentum. This small fade follows the scroll position.
struct ShelfScrollFeedback: ViewModifier {
    @EnvironmentObject var look: Appearance
    @Environment(\.accessibilityReduceMotion) private var reduced
    func body(content: Content) -> some View {
        if look.motionAllowed && look.scrollEffects && !reduced {
            content.scrollTransition(.interactive, axis: .horizontal) { view, phase in
                view.opacity(phase.isIdentity ? 1 : 0.86)
            }
        } else { content }
    }
}

// Fade only the arriving page. History restoration bypasses this effect.
struct PageArrival: ViewModifier {
    let animation: Animation?
    @State private var visible = true
    func body(content: Content) -> some View {
        content.opacity(visible ? 1 : 0.88)
            .onAppear {
                guard let animation else { return }
                visible = false
                DispatchQueue.main.async {
                    withAnimation(animation) { visible = true }
                }
            }
    }
}
