import CafecitoCore
@testable import CafecitoData
import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

struct DroppedImageStoreTests {
    private let id = UUID(uuidString: "123E4567-E89B-12D3-A456-426614174000") ?? UUID()
    private let now = Date(timeIntervalSince1970: 1_798_000_000)

    @Test func `saves a tiff drop as a private png`() throws {
        let directory = try makeDirectory()
        let store = makeStore(directory)
        let url = try store.save(try tinyImage(as: .tiff))
        #expect(url == directory.appending(path: DroppedImagePolicy.fileName(date: now, id: id)))
        let bytes = try Data(contentsOf: url)
        #expect(bytes.prefix(8) == Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]))
        let source = try #require(CGImageSourceCreateWithData(bytes as CFData, nil))
        #expect(CGImageSourceGetCount(source) == 1)
        #expect(try permissions(of: url) == 0o600)
        #expect(try permissions(of: directory) == 0o700)
    }

    @Test func `tightens an existing folder to owner only`() throws {
        let directory = try makeDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        _ = try makeStore(directory).save(try tinyImage(as: .png))
        #expect(try permissions(of: directory) == 0o700)
    }

    @Test func `refuses data that is not an image`() throws {
        #expect(throws: DroppedImageError.unreadable) {
            try makeStore(makeDirectory()).save(Data("not an image".utf8))
        }
    }

    @Test func `refuses a file over the byte limit before decoding it`() throws {
        let big = Data(count: DroppedImagePolicy.maximumBytes + 1)
        #expect(throws: DroppedImageError.tooLargeFile(bytes: big.count)) {
            try makeStore(makeDirectory()).save(big)
        }
    }

    @Test func `refuses an image with too many pixels before decoding it`() throws {
        let (now, id) = (now, id)
        let store = DroppedImageStore(directory: try makeDirectory(), now: { now }, makeID: { id }, maximumPixels: 3)
        let image = try tinyImage(as: .png)
        #expect(throws: DroppedImageError.tooLargeImage(width: 2, height: 2)) {
            try store.save(image)
        }
    }

    @Test func `cleaning up skips a folder that has an owned name`() throws {
        let directory = try makeDirectory()
        let trap = directory.appending(path: DroppedImagePolicy.fileName(date: now, id: id))
        try FileManager.default.createDirectory(at: trap, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(-3 * 24 * 60 * 60)], ofItemAtPath: trap.path)
        #expect(makeStore(directory).cleanUp() == nil)
        #expect(FileManager.default.fileExists(atPath: trap.path))
    }

    @Test func `reports a folder that cannot be created`() throws {
        let blocker = try makeDirectory()
        try FileManager.default.createDirectory(at: blocker.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: blocker)
        let store = makeStore(blocker.appending(path: "inside"))
        #expect {
            try store.save(try tinyImage(as: .png))
        } throws: { error in
            guard case .cannotSave = error as? DroppedImageError else { return false }
            return true
        }
    }

    @Test func `cleaning up removes old owned files and leaves other files`() throws {
        let directory = try makeDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let old = directory.appending(path: DroppedImagePolicy.fileName(date: now, id: id))
        let foreign = directory.appending(path: "notes.txt")
        for url in [old, foreign] {
            try Data("x".utf8).write(to: url)
            try FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(-3 * 24 * 60 * 60)], ofItemAtPath: url.path)
        }
        #expect(makeStore(directory).cleanUp() == nil)
        #expect(!FileManager.default.fileExists(atPath: old.path))
        #expect(FileManager.default.fileExists(atPath: foreign.path))
    }

    @Test func `saving trims the folder to the newest files`() throws {
        let directory = try makeDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let current = Date()
        for index in 0..<DroppedImagePolicy.maximumCount {
            let url = directory.appending(path: DroppedImagePolicy.fileName(date: now, id: UUID()))
            try Data("x".utf8).write(to: url)
            try FileManager.default.setAttributes([.modificationDate: current.addingTimeInterval(-Double(index + 1))], ofItemAtPath: url.path)
        }
        let saved = try DroppedImageStore(directory: directory, now: { current }, makeID: { UUID() }).save(try tinyImage(as: .png))
        #expect(FileManager.default.fileExists(atPath: saved.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).count == DroppedImagePolicy.maximumCount)
    }

    @Test func `cleaning up a missing folder is not an error`() throws {
        #expect(makeStore(try makeDirectory()).cleanUp() == nil)
    }

    private func makeStore(_ directory: URL) -> DroppedImageStore {
        let (now, id) = (now, id)
        return DroppedImageStore(directory: directory, now: { now }, makeID: { id })
    }

    private func makeDirectory() throws -> URL {
        let base = FileManager.default.temporaryDirectory.appending(path: "cafecito-image-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        return base.appending(path: "DroppedImages", directoryHint: .isDirectory)
    }

    private func permissions(of url: URL) throws -> Int {
        try #require(FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int)
    }

    private func tinyImage(as type: UTType) throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue,
        ))
        context.setFillColor(CGColor(red: 1, green: 0.5, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        let image = try #require(context.makeImage())
        let output = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return output as Data
    }
}
