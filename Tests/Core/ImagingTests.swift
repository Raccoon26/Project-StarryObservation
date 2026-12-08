import Foundation
import XCTest
@testable import StarryCore

final class ImagingTests: XCTestCase {
    func testTileParityAndPrecisionAtEveryPixel() throws {
        let size = try XCTUnwrap(ImageDimensions(width: 17, height: 13))
        let fixtures = (0..<257).map { frame in
            (0..<size.pixelCount).map { pixel in Float((frame + pixel * 3) % 255) / 255 }
        }
        var full = LinearStack(dimensions: size)
        var tiled = LinearStack(dimensions: size)
        for samples in fixtures {
            try full.acceptAligned(samples, tilePixels: .max)
            try tiled.acceptAligned(samples, tilePixels: 31)
        }
        XCTAssertEqual(tiled.dimensions, size)
        XCTAssertEqual(tiled.acceptedFrames, 257)
        for index in 0..<size.pixelCount {
            let expected = fixtures.reduce(0.0) { $0 + Double($1[index]) } / 257
            XCTAssertEqual(tiled.mean(at: index), full.mean(at: index))
            XCTAssertEqual(try XCTUnwrap(tiled.mean(at: index)), expected, accuracy: 1e-15)
        }
        XCTAssertNil(tiled.mean(at: size.pixelCount))
    }

    func testInvalidInputDoesNotMutateStack() throws {
        let size = try XCTUnwrap(ImageDimensions(width: 2, height: 2))
        var stack = LinearStack(dimensions: size)
        XCTAssertNil(stack.mean(at: 0))
        try stack.acceptAligned([1, 0.5, 0, 1], tilePixels: 3)
        for bad: [Float] in [[0, 0, 0, .nan], [1, 1, 1, 2], [0, 0, 0, -.infinity], [0, 1]] {
            XCTAssertThrowsError(try stack.acceptAligned(bad, tilePixels: 1))
        }
        XCTAssertThrowsError(try stack.acceptAligned([1, 1, 1, 1], tilePixels: 0))
        XCTAssertEqual(stack.acceptedFrames, 1)
        XCTAssertEqual(stack.mean(at: 0), 1)
    }

    func testQueueBackpressureUnderConcurrentOffer() {
        let inbox = FrameInbox()
        XCTAssertNil(inbox.take())
        let group = DispatchGroup()
        for index in 0..<64 {
            DispatchQueue.global().async(group: group) { _ = inbox.offer([Float(index)]) }
        }
        group.wait()
        XCTAssertNotNil(inbox.take())
        XCTAssertNil(inbox.take())
        XCTAssertTrue(inbox.offer([0.5]))
        XCTAssertFalse(inbox.offer([1]))
        XCTAssertEqual(inbox.take(), [0.5])
    }

    func testTwoGenerationsStayBoundedAndRestoreLatest() throws {
        try withStore { directory, size, store in
            XCTAssertNil(try store.restore())
            var stack = LinearStack(dimensions: size)
            XCTAssertThrowsError(try store.save(stack))
            for value in 1...12 {
                try stack.acceptAligned([Float(value) / 16, 0.5], tilePixels: 1)
                try store.save(stack)
            }
            let restored = try XCTUnwrap(store.restore())
            XCTAssertEqual(restored.dimensions, size)
            XCTAssertEqual(restored.acceptedFrames, 12)
            XCTAssertEqual(restored.mean(at: 0), stack.mean(at: 0))
            XCTAssertThrowsError(try store.save(stack)) { XCTAssertEqual($0 as? CheckpointError, .staleGeneration) }
            let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey])
            XCTAssertEqual(files.count, 2)
            XCTAssertEqual(try files.map { try $0.resourceValues(forKeys: [.fileSizeKey]).fileSize }, [store.generationBytes, store.generationBytes])
        }
    }

    func testCorruptionAndInterruptedStagingPreserveLastGoodGeneration() throws {
        try withStore { directory, size, store in
            var stack = LinearStack(dimensions: size)
            try stack.acceptAligned([0.25, 0.5], tilePixels: 1)
            try store.save(stack)
            try stack.acceptAligned([1, 1], tilePixels: 1)
            try store.save(stack)
            let newest = directory.appendingPathComponent("checkpoint-b.stack")
            var damaged = try Data(contentsOf: newest)
            damaged[33] ^= 1
            try damaged.write(to: newest)
            let pending = directory.appendingPathComponent("checkpoint.pending")
            try Data([255]).write(to: pending)
            XCTAssertEqual(try store.restore()?.acceptedFrames, 1)
            XCTAssertEqual(try store.restore()?.mean(at: 0), 0.25)
            try store.save(stack)
            XCTAssertEqual(try store.restore()?.acceptedFrames, 2)
            XCTAssertFalse(FileManager.default.fileExists(atPath: pending.path))
        }
    }

    func testAllInvalidGenerationsAreRetainedAndReported() throws {
        try withStore { directory, size, store in
            let existing = directory.appendingPathComponent("checkpoint-a.stack")
            let bytes = Data("unknown version".utf8)
            try bytes.write(to: existing)
            var stack = LinearStack(dimensions: size)
            try stack.acceptAligned([0, 0], tilePixels: 2)
            for attempt in [{ _ = try store.restore() }, { try store.save(stack) }] {
                XCTAssertThrowsError(try attempt()) {
                    XCTAssertEqual($0 as? CheckpointError, .noValidGeneration)
                }
            }
            XCTAssertEqual(try Data(contentsOf: existing), bytes)
        }
    }

    func testFailedStagingLeavesVerifiedGenerationUntouched() throws {
        try withStore { directory, size, store in
            var stack = LinearStack(dimensions: size)
            try stack.acceptAligned([0, 0], tilePixels: 2)
            try store.save(stack)
            let target = directory.appendingPathComponent("checkpoint-b.stack")
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
            try stack.acceptAligned([1, 1], tilePixels: 2)
            XCTAssertThrowsError(try store.save(stack))
            try FileManager.default.removeItem(at: target)
            XCTAssertEqual(try store.restore()?.acceptedFrames, 1)
            XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent("checkpoint.pending").path))
        }
    }

    func testMaximumExactFrameCountRejectsOverflowWithoutMutation() throws {
        let size = try XCTUnwrap(ImageDimensions(width: 1, height: 1))
        var stack = LinearStack(dimensions: size)
        stack.acceptedFrames = (1 << 53) - 1
        stack.sums[0] = Double(stack.acceptedFrames) * 0.5
        try stack.acceptAligned([0.5], tilePixels: 1)
        XCTAssertEqual(stack.acceptedFrames, 1 << 53)
        XCTAssertEqual(stack.mean(at: 0), 0.5)
        XCTAssertThrowsError(try stack.acceptAligned([1], tilePixels: 1)) {
            XCTAssertEqual($0 as? StackError, .frameCountOverflow)
        }
        XCTAssertEqual(stack.acceptedFrames, 1 << 53)
        XCTAssertEqual(stack.mean(at: 0), 0.5)
    }

    func testChecksumValidInvalidSumDoesNotDisplaceLastGoodGeneration() throws {
        try withStore { directory, size, store in
            var stack = LinearStack(dimensions: size)
            try stack.acceptAligned([0.25, 0.5], tilePixels: 1)
            try store.save(stack)
            try stack.acceptAligned([0.25, 0.5], tilePixels: 1)
            try store.save(stack)

            let newest = directory.appendingPathComponent("checkpoint-b.stack")
            var bytes = try Data(contentsOf: newest)
            let invalid = withUnsafeBytes(of: Double.infinity.bitPattern.littleEndian) { Array($0) }
            bytes.replaceSubrange(32..<40, with: invalid)
            let checksum = bytes.dropLast(8).reduce(UInt64(14_695_981_039_346_656_037)) {
                ($0 ^ UInt64($1)) &* 1_099_511_628_211
            }
            bytes.replaceSubrange((bytes.count - 8)..<bytes.count,
                                  with: withUnsafeBytes(of: checksum.littleEndian) { Array($0) })
            try bytes.write(to: newest)

            XCTAssertEqual(try store.restore()?.acceptedFrames, 1)
            try store.save(stack)
            XCTAssertEqual(try store.restore()?.acceptedFrames, 2)
            XCTAssertEqual(try store.restore()?.mean(at: 0), 0.25)
        }
    }

    func testUnexpectedStagingDirectoryAndItsContentsArePreserved() throws {
        try withStore { directory, size, store in
            var stack = LinearStack(dimensions: size)
            try stack.acceptAligned([0, 1], tilePixels: 2)
            try store.save(stack)

            let staging = directory.appendingPathComponent("checkpoint.pending")
            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
            let result = staging.appendingPathComponent("user-data")
            try Data([42]).write(to: result)
            try stack.acceptAligned([1, 0], tilePixels: 2)
            XCTAssertThrowsError(try store.save(stack)) {
                XCTAssertEqual($0 as? CheckpointError, .invalidStagingEntry)
            }
            XCTAssertEqual(try Data(contentsOf: result), Data([42]))
            XCTAssertEqual(try store.restore()?.acceptedFrames, 1)
        }
    }

    func testCheckpointSymbolicLinkIsNotAcceptedAsGeneration() throws {
        try withStore { directory, size, store in
            var stack = LinearStack(dimensions: size)
            try stack.acceptAligned([0.5, 0.5], tilePixels: 2)
            try store.save(stack)
            let slot = directory.appendingPathComponent("checkpoint-a.stack")
            let retained = directory.appendingPathComponent("retained")
            try FileManager.default.moveItem(at: slot, to: retained)
            try FileManager.default.createSymbolicLink(at: slot, withDestinationURL: retained)
            XCTAssertThrowsError(try store.restore()) {
                XCTAssertEqual($0 as? CheckpointError, .noValidGeneration)
            }
            XCTAssertEqual(try Data(contentsOf: retained).count, store.generationBytes)
        }
    }

    private func withStore(_ action: (URL, ImageDimensions, CheckpointStore) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let size = try XCTUnwrap(ImageDimensions(width: 2, height: 1))
        try action(directory, size, CheckpointStore(directory: directory, dimensions: size))
    }
}
