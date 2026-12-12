import Foundation

public enum OrientationError: Error, Equatable, Sendable {
    case invalidRotation, invalidVector, invalidDirection, incompatibleReference
}

/// Active right-handed rotation. Composition a * b applies b first.
public struct OrientationQuaternion: Equatable, Sendable {
    public let vector: SIMD3<Double>
    public let scalar: Double

    public init(x: Double, y: Double, z: Double, w: Double) throws {
        let scale = max(abs(x), abs(y), abs(z), abs(w))
        guard x.isFinite, y.isFinite, z.isFinite, w.isFinite, scale > 0 else {
            throw OrientationError.invalidRotation
        }
        let v = SIMD3(x, y, z) / scale
        let s = w / scale
        let length = sqrt(dot(v, v) + s * s)
        self.init(unitVector: v / length, scalar: s / length)
    }

    private init(unitVector: SIMD3<Double>, scalar: Double) {
        vector = unitVector
        self.scalar = scalar
    }

    public static let identity = Self(unitVector: .zero, scalar: 1)
    public var inverse: Self { Self(unitVector: -vector, scalar: scalar) }

    public init(axis: SIMD3<Double>, radians: Double) throws {
        guard radians.isFinite else { throw OrientationError.invalidRotation }
        let unit = try orientationUnit(axis)
        self.init(unitVector: unit * sin(radians / 2), scalar: cos(radians / 2))
    }

    public init(columns: (SIMD3<Double>, SIMD3<Double>, SIMD3<Double>)) throws {
        let (x, y, z) = columns
        let tolerance = 1e-8
        guard [dot(x,x), dot(y,y), dot(z,z), dot(cross(x,y),z)].allSatisfy({ abs($0 - 1) < tolerance }),
              [dot(x,y), dot(y,z), dot(z,x)].allSatisfy({ abs($0) < tolerance }) else {
            throw OrientationError.invalidRotation
        }
        // Select the largest quaternion component to avoid division near 180°.
        let terms = [1 + x.x + y.y + z.z, 1 + x.x - y.y - z.z,
                     1 - x.x + y.y - z.z, 1 - x.x - y.y + z.z]
        let index = terms.indices.max { terms[$0] < terms[$1] } ?? 0
        let s = 2 * sqrt(terms[index])
        switch index {
        case 0: try self.init(x: (y.z-z.y)/s, y: (z.x-x.z)/s, z: (x.y-y.x)/s, w: s/4)
        case 1: try self.init(x: s/4, y: (x.y+y.x)/s, z: (x.z+z.x)/s, w: (y.z-z.y)/s)
        case 2: try self.init(x: (x.y+y.x)/s, y: s/4, z: (y.z+z.y)/s, w: (z.x-x.z)/s)
        default: try self.init(x: (x.z+z.x)/s, y: (y.z+z.y)/s, z: s/4, w: (x.y-y.x)/s)
        }
    }

    public var columns: (SIMD3<Double>, SIMD3<Double>, SIMD3<Double>) {
        (rotate(SIMD3(1,0,0)), rotate(SIMD3(0,1,0)), rotate(SIMD3(0,0,1)))
    }

    public func rotate(_ input: SIMD3<Double>) -> SIMD3<Double> {
        let twice = 2 * cross(vector, input)
        return input + scalar * twice + cross(vector, twice)
    }

    public static func * (lhs: Self, rhs: Self) -> Self {
        let v = lhs.scalar * rhs.vector + rhs.scalar * lhs.vector + cross(lhs.vector, rhs.vector)
        let w = lhs.scalar * rhs.scalar - dot(lhs.vector, rhs.vector)
        let length = sqrt(dot(v,v) + w*w)
        return Self(unitVector: v / length, scalar: w / length)
    }

    public func separationDegrees(from other: Self) -> Double {
        let relative = inverse * other
        return 2 * atan2(norm(relative.vector), abs(relative.scalar)) / radians
    }

    public func interpolated(to other: Self, fraction: Double) throws -> Self {
        guard fraction.isFinite, (0...1).contains(fraction) else { throw OrientationError.invalidRotation }
        let cosine = dot(vector, other.vector) + scalar * other.scalar
        let sign = cosine < 0 ? -1.0 : 1.0
        let angle = acos(min(1, abs(cosine)))
        let weights = angle < 1e-6
            ? (1 - fraction, fraction * sign)
            : (sin((1-fraction)*angle)/sin(angle), sign*sin(fraction*angle)/sin(angle))
        let v = vector * weights.0 + other.vector * weights.1
        return try Self(x: v.x, y: v.y, z: v.z, w: scalar * weights.0 + other.scalar * weights.1)
    }

    public static func aligning(_ from: SIMD3<Double>, to target: SIMD3<Double>) throws -> Self {
        let a = try orientationUnit(from), b = try orientationUnit(target)
        let product = cross(a,b)
        let length = norm(product)
        let cosine = dot(a,b)
        if length > 1e-12 { return try Self(axis: product, radians: atan2(length, cosine)) }
        if cosine >= 0 { return .identity }
        let basis = abs(a.x) < 0.8 ? SIMD3<Double>(1,0,0) : SIMD3<Double>(0,1,0)
        return try Self(axis: cross(a,basis), radians: .pi)
    }
}

func orientationUnit(_ vector: SIMD3<Double>) throws -> SIMD3<Double> {
    let scale = max(abs(vector.x), abs(vector.y), abs(vector.z))
    guard vector.x.isFinite, vector.y.isFinite, vector.z.isFinite, scale > 0 else {
        throw OrientationError.invalidVector
    }
    let scaled = vector / scale
    return scaled / norm(scaled)
}

func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
    SIMD3(a.y*b.z-a.z*b.y, a.z*b.x-a.x*b.z, a.x*b.y-a.y*b.x)
}
