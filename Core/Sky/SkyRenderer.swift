import Foundation

public struct SkyMark: Sendable {
    public let object: SkyObject
    public let center: SkyPoint
    public let radius: Double
}

public struct SkyLabel: Equatable, Sendable {
    public let title: String
    public let position: SkyPoint
}

public struct SkyFrame: Sendable {
    public let marks: [SkyMark]
    public let labels: [SkyLabel]
    public let strokes: [SkyStroke.Kind: [SkySegment]]
    public let candidatesExamined: Int

    public func closest(to point: SkyPoint, radius: Double = 22) -> SkyObject? {
        guard radius.isFinite, radius > 0 else { return nil }
        var closest: SkyMark?
        var distance = radius * radius
        for mark in marks.reversed() {
            let dx = mark.center.x - point.x, dy = mark.center.y - point.y
            let square = dx * dx + dy * dy
            if square < distance {
                distance = square
                closest = mark
            }
        }
        return closest?.object
    }
}

public enum SkyRenderer {
    public static func frame(scene: SkyScene, viewport: SkyViewport, options: SkyPreferences,
                             titles: [String: String] = [:], labelSizes: [String: SkyPoint] = [:],
                             selected: NavigationID? = nil, defaultLabelSize: Double = 12) throws -> SkyFrame {
        var marks = [SkyMark]()
        var candidatesExamined = 0
        let fov = viewport.fieldOfView
        let lodLimit = min(options.magnitudeLimit, fov >= 90 ? 4.5 : fov >= 45 ? 6.0 : 12.0)
        let threshold = scene.catalog.grid.threshold(for: viewport)
        let labelSize = defaultLabelSize.isFinite && defaultLabelSize > 0 ? defaultLabelSize : 12
        func project(_ object: SkyObject) {
            guard options.categories.contains(object.category),
                  options.belowHorizon || object.direction.altitudeDegrees >= 0 else { return }
            if object.category == .constellation && !options.labels { return }
            if object.category == .star, object.id != selected {
                // Unknown brightness stays unknown. At the widest scale it does not crowd the view.
                guard object.magnitude.map({ $0 <= lodLimit }) ?? (fov < 45) else { return }
            }
            guard let center = viewport.project(object.vector) else { return }
            let radius: Double
            switch object.category {
            case .star: radius = max(0.75, min(3.4, 2.9 - ((object.magnitude ?? 4.5) * 0.36)))
            case .solarSystem: radius = object.body == .sun || object.body == .moon ? 5 : 3.4
            case .deepSky: radius = 4
            case .constellation: radius = 0
            }
            marks.append(SkyMark(object: object, center: center, radius: radius))
        }
        for cell in scene.catalog.grid.cells where dot(cell.center, viewport.viewingAxis) >= threshold {
            try Task.checkCancellation()
            candidatesExamined += cell.objects.count
            for object in cell.objects { project(object) }
        }
        for body in scene.bodies { project(body) }
        if let selected, let index = marks.firstIndex(where: { $0.object.id == selected }) {
            marks.append(marks.remove(at: index))
        }

        var paths = [SkyStroke.Kind: [SkySegment]]()
        for stroke in scene.strokes + scene.catalog.strokes {
            if stroke.kind == .equatorial && !options.grid { continue }
            if (stroke.kind == .constellationLine || stroke.kind == .constellationBoundary) &&
                !options.categories.contains(.constellation) { continue }
            for (a, b) in zip(stroke.samples, stroke.samples.dropFirst()) {
                let rays = options.belowHorizon ? (a, b) : aboveHorizon(a, b)
                if let (start, end) = rays, let segment = viewport.segment(start, end) {
                    paths[stroke.kind, default: []].append(segment)
                }
            }
        }
        var labels = [SkyLabel]()
        var occupied = [LabelBounds]()
        func label(_ title: String, near point: SkyPoint, offset: Double) {
            let size = labelSizes[title] ?? SkyPoint(x: Double(title.count) * labelSize + 8, y: labelSize * 1.5 + 2)
            let box = LabelBounds(x: point.x + offset, y: point.y - size.y - 4, width: size.x, height: size.y)
            guard box.x >= 0, box.y >= 0, box.x + box.width <= viewport.width, box.y + box.height <= viewport.height,
                  !occupied.contains(where: { $0.intersects(box) }) else { return }
            occupied.append(box)
            labels.append(SkyLabel(title: title, position: SkyPoint(x: box.x, y: box.y)))
        }
        if options.labels {
            // The selected label takes precedence. Brightness and then identity break other ties.
            let names = marks.filter {
                let object = $0.object
                return (object.label != nil || titles[object.id.value] != nil) &&
                    (object.id == selected || object.category != .star || fov < 70 || (object.magnitude ?? 5) < 2)
            }.sorted { a, b in
                if a.object.id == b.object.id { return false }
                if a.object.id == selected { return true }
                if b.object.id == selected { return false }
                let am = a.object.magnitude ?? 0, bm = b.object.magnitude ?? 0
                return am == bm ? a.object.id.value < b.object.id.value : am < bm
            }
            for mark in names.prefix(48) {
                if let title = titles[mark.object.id.value] ?? mark.object.label {
                    label(title, near: mark.center, offset: mark.radius + 4)
                }
            }
        }
        for guide in scene.guides where options.belowHorizon || guide.direction.altitudeDegrees >= 0 {
            if let title = titles[guide.key], let point = viewport.project(guide.direction) {
                label(title, near: point, offset: 4)
            }
        }
        return SkyFrame(marks: marks, labels: labels, strokes: paths, candidatesExamined: candidatesExamined)
    }

    /// The minor great-circle arc lies in the origin/chord plane. Normalize its z=0 intersection.
    static func aboveHorizon(_ first: SIMD3<Double>, _ last: SIMD3<Double>) -> (SIMD3<Double>, SIMD3<Double>)? {
        if first.z >= 0 && last.z >= 0 { return (first, last) }
        guard (first.z >= 0) != (last.z >= 0) else { return nil }
        let fraction = first.z / (first.z - last.z)
        guard let crossing = try? orientationUnit(first + fraction * (last - first)) else { return nil }
        return first.z >= 0 ? (first, crossing) : (crossing, last)
    }
}

private struct LabelBounds {
    let x: Double
    let y: Double
    let width: Double
    let height: Double

    func intersects(_ other: Self) -> Bool {
        x < other.x + other.width + 4 && x + width + 4 > other.x &&
            y < other.y + other.height + 4 && y + height + 4 > other.y
    }
}
