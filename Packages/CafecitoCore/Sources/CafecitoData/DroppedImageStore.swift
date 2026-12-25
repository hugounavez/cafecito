import CafecitoCore
import Foundation
import ImageIO
import os
import UniformTypeIdentifiers

public struct DroppedImageStore: Sendable {
    private static let logger = Logger(subsystem: "Cafecito", category: "DroppedImages")

    private let directory: URL
    private let maximumPixels: Int
    private let now: @Sendable () -> Date
    private let makeID: @Sendable () -> UUID

    public init(
        directory: URL = FileManager.default.temporaryDirectory.appending(path: "Cafecito/DroppedImages", directoryHint: .isDirectory),
        now: @escaping @Sendable () -> Date = Date.init,
        makeID: @escaping @Sendable () -> UUID = UUID.init,
        maximumPixels: Int = DroppedImagePolicy.maximumPixels,
    ) {
        self.maximumPixels = maximumPixels
        self.directory = directory
        self.now = now
        self.makeID = makeID
    }

    public func save(_ data: Data) throws(DroppedImageError) -> URL {
        if let error = DroppedImagePolicy.check(byteCount: data.count) { throw error }
        let png = try Self.pngData(from: data, maximumPixels: maximumPixels)
        if let error = DroppedImagePolicy.check(byteCount: png.count) { throw error }
        let url = directory.appending(path: DroppedImagePolicy.fileName(date: now(), id: makeID()))
        let manager = FileManager.default
        do {
            try manager.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
            try png.write(to: url, options: .atomic)
            try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            throw .cannotSave(error.localizedDescription)
        }
        cleanUp()
        return url
    }

    @discardableResult
    public func cleanUp() -> (any Error)? {
        let manager = FileManager.default
        var firstError: (any Error)?
        do {
            let urls = try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey])
            let files = urls.compactMap { url -> DroppedImagePolicy.File? in
                let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey])
                guard values?.isRegularFile == true, let modified = values?.contentModificationDate else { return nil }
                return DroppedImagePolicy.File(name: url.lastPathComponent, modified: modified)
            }
            for name in DroppedImagePolicy.filesToDelete(files, now: now()) {
                do {
                    try manager.removeItem(at: directory.appending(path: name))
                } catch let error as CocoaError where error.code == .fileNoSuchFile {
                    continue
                } catch {
                    Self.logger.error("Could not remove old dropped image \(name, privacy: .public): \(error.localizedDescription, privacy: .public)")
                    firstError = firstError ?? error
                }
            }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        } catch {
            Self.logger.error("Could not list dropped images: \(error.localizedDescription, privacy: .public)")
            return error
        }
        return firstError
    }

    private static func pngData(from data: Data, maximumPixels: Int) throws(DroppedImageError) -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { throw .unreadable }
        if let error = DroppedImagePolicy.check(width: width, height: height, maximumPixels: maximumPixels) { throw error }
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw .unreadable }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil) else {
            throw .cannotSave("PNG encoding is not available.")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw .cannotSave("The image could not be converted to PNG.") }
        return output as Data
    }
}
