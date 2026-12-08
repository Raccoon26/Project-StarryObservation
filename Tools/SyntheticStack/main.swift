import Foundation
import StarryCore

let arguments = CommandLine.arguments.dropFirst().compactMap(Int.init)
guard arguments.count == 3, CommandLine.arguments.count == 4,
      let size = ImageDimensions(width: arguments[0], height: arguments[1]),
      arguments[2] >= 3 else {
    FileHandle.standardError.write(Data("Usage: SyntheticStack <width> <height> <frame-count >= 3>\n".utf8))
    exit(64)
}
let work = FileManager.default.temporaryDirectory.appendingPathComponent("starry-stack-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: work) }
try run(size: size, count: arguments[2], work: work)

func run(size: ImageDimensions, count: Int, work: URL) throws {
    let store = try CheckpointStore(directory: work, dimensions: size)
    let inbox = FrameInbox()
    var stack: LinearStack? = LinearStack(dimensions: size)
    let clock = ContinuousClock()
    let elapsed = try clock.measure {
        for number in 1...count {
            let input = Array(repeating: Float(number.isMultiple(of: 2) ? 0.75 : 0.25), count: size.pixelCount)
            precondition(inbox.offer(input))
            precondition(!inbox.offer(input))
            try stack?.acceptAligned(inbox.take()!, tilePixels: 65_536)
            if number == 1 || number == 2 || number == count {
                if let active = stack { try store.save(active) }
            }
        }
    }
    stack = nil
    guard let recovered = try store.restore() else { fatalError("missing verified generation") }
    let expected = (0.75 * Double(count / 2) + 0.25 * Double(count - count / 2)) / Double(count)
    precondition(recovered.dimensions == size && recovered.acceptedFrames == UInt64(count))
    precondition(recovered.mean(at: 0) == expected && recovered.mean(at: size.pixelCount - 1) == expected)
    let files = try FileManager.default.contentsOfDirectory(at: work, includingPropertiesForKeys: [.fileSizeKey])
    let bytes = try files.reduce(0) { partial, file in
        partial + (try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
    }
    precondition(files.count == 2 && bytes == 2 * store.generationBytes)
    print("synthetic \(size.width)×\(size.height) frames=\(count) mean=\(expected) checkpointBytes=\(bytes) stagingPeakBound=\(3 * store.generationBytes) processAndCheckpoint=\(elapsed)")
}
