import StarryCore
import SwiftUI

struct SkyCanvas: View {
    let frame: SkyFrame?
    let selected: NavigationID?
    let labelSize: CGFloat
    @Environment(\.designColors) private var colors
    @Environment(\.designTheme) private var theme
    @Environment(\.colorSchemeContrast) private var contrast
    #if DEBUG
    @Environment(\.skyDrawProbe) private var probe
    #endif

    var body: some View {
        Canvas { context, size in
            var crosshair = Path()
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            crosshair.move(to: CGPoint(x: center.x - 7, y: center.y))
            crosshair.addLine(to: CGPoint(x: center.x + 7, y: center.y))
            crosshair.move(to: CGPoint(x: center.x, y: center.y - 7))
            crosshair.addLine(to: CGPoint(x: center.x, y: center.y + 7))

            if let frame {
                drawStrokes(frame, in: context)
                drawMarks(frame, in: context)
                for label in frame.labels {
                    context.draw(Text(verbatim: label.title).font(.system(size: labelSize, weight: .medium))
                        .foregroundStyle(colors.text), at: label.position.cgPoint, anchor: .topLeading)
                }
            }
            context.stroke(crosshair, with: .color(colors.selectedObject), lineWidth: 1)
            #if DEBUG
            if let probe { Task { @MainActor in probe.finish(probe.sequence) } }
            #endif
        }
        .background {
            if theme == .standard {
                colors.surface.overlay {
                    RadialGradient(colors: [colors.primary.opacity(0.18), colors.background],
                                   center: .center, startRadius: 0, endRadius: 255)
                }
            } else {
                colors.background
            }
        }
        // Screen X always points right. RTL applies to the surrounding controls.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func drawStrokes(_ frame: SkyFrame, in context: GraphicsContext) {
        let order: [SkyStroke.Kind] = [.equatorial, .constellationBoundary, .constellationLine, .horizon]
        for kind in order {
            guard let segments = frame.strokes[kind] else { continue }
            var path = Path()
            for segment in segments {
                path.move(to: segment.start.cgPoint)
                path.addLine(to: segment.end.cgPoint)
            }
            switch kind {
            case .horizon:
                context.stroke(path, with: .color(colors.info), lineWidth: 1.4)
            case .equatorial:
                context.stroke(path, with: .color(colors.skyGrid.opacity(contrast == .increased ? 0.9 : 0.48)), lineWidth: 0.7)
            case .constellationBoundary:
                context.stroke(path, with: .color(colors.constellationLine.opacity(0.62)),
                               style: StrokeStyle(lineWidth: 0.8, dash: [2, 3]))
            case .constellationLine:
                context.stroke(path, with: .color(colors.constellationLine), lineWidth: 1.1)
            }
        }
    }

    private func drawMarks(_ frame: SkyFrame, in context: GraphicsContext) {
        var starPaths = [SkyTint: Path]()
        var bodies = Path()
        var deepSky = Path()
        var highlight = Path()
        for mark in frame.marks {
            let x = mark.center.x, y = mark.center.y, r = mark.radius
            let bounds = CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)
            switch mark.object.category {
            case .star:
                starPaths[mark.object.tint, default: Path()].addEllipse(in: bounds)
            case .solarSystem:
                bodies.addEllipse(in: bounds)
            case .deepSky:
                deepSky.move(to: CGPoint(x: x, y: y - r))
                deepSky.addLines([CGPoint(x: x, y: y - r), CGPoint(x: x + r, y: y),
                                  CGPoint(x: x, y: y + r), CGPoint(x: x - r, y: y)])
                deepSky.closeSubpath()
            case .constellation:
                break
            }
            if mark.object.id == selected {
                highlight.addEllipse(in: bounds.insetBy(dx: -6, dy: -6))
            }
        }
        for tint in SkyTint.allCases {
            guard let path = starPaths[tint] else { continue }
            let color: Color
            switch tint {
            case .neutral: color = colors.textSecondary
            case .cool: color = colors.info
            case .warm: color = colors.warning
            case .selected: color = colors.selectedObject
            }
            context.fill(path, with: .color(color))
        }
        context.fill(bodies, with: .color(colors.text))
        context.stroke(deepSky, with: .color(colors.constellationLine), lineWidth: 1.2)
        context.stroke(highlight, with: .color(colors.selectedObject), lineWidth: 1.6)
    }
}

extension SkyPoint {
    var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}
