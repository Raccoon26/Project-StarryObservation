public enum StackError: Error, Equatable {
    case dimensionsMismatch, invalidSamples, invalidTileSize, frameCountOverflow
}

/// Prototype for already registered monochrome linear samples in [0, 1].
public struct LinearStack: Sendable {
    public let dimensions: ImageDimensions
    public internal(set) var acceptedFrames: UInt64
    internal var sums: [Double]

    public init(dimensions: ImageDimensions) {
        self.dimensions = dimensions
        acceptedFrames = 0
        sums = Array(repeating: 0, count: dimensions.pixelCount)
    }

    public mutating func acceptAligned(_ samples: [Float], tilePixels: Int) throws {
        guard samples.count == dimensions.pixelCount else { throw StackError.dimensionsMismatch }
        guard tilePixels > 0 else { throw StackError.invalidTileSize }
        guard samples.allSatisfy({ $0.isFinite && $0 >= 0 && $0 <= 1 }) else {
            throw StackError.invalidSamples
        }
        // Keep each integer frame count exactly representable in the Double divisor.
        guard acceptedFrames < 1 << 53 else { throw StackError.frameCountOverflow }
        var start = 0
        while start < samples.count {
            let end = start + min(tilePixels, samples.count - start)
            for index in start..<end {
                sums[index] += Double(samples[index])
            }
            start = end
        }
        acceptedFrames += 1
    }

    public func mean(at pixel: Int) -> Double? {
        guard acceptedFrames > 0, sums.indices.contains(pixel) else { return nil }
        return sums[pixel] / Double(acceptedFrames)
    }
}
