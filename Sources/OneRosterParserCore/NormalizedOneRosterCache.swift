import CryptoKit
import Foundation

public struct NormalizedOneRosterCache: Sendable {
    private struct CacheEnvelope: Codable {
        let sourcePath: String
        let fileSize: UInt64
        let modificationDate: Date
        let export: NormalizedOneRosterExport
    }

    public init() {}

    public func loadExport(for sourceURL: URL) throws -> NormalizedOneRosterExport? {
        let cacheURL = try cacheFileURL(for: sourceURL)
        guard FileManager.default.fileExists(atPath: cacheURL.path) else {
            return nil
        }

        let sourceAttributes = try FileManager.default.attributesOfItem(atPath: sourceURL.path)
        let sourceSize = sourceAttributes[.size] as? UInt64 ?? 0
        let sourceDate = sourceAttributes[.modificationDate] as? Date ?? .distantPast

        let data = try Data(contentsOf: cacheURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let envelope = try decoder.decode(CacheEnvelope.self, from: data)

        guard envelope.sourcePath == sourceURL.path,
              envelope.fileSize == sourceSize,
              envelope.modificationDate == sourceDate else {
            return nil
        }

        return envelope.export
    }

    public func save(export: NormalizedOneRosterExport, for sourceURL: URL) throws {
        let cacheURL = try cacheFileURL(for: sourceURL)
        let directory = cacheURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let attributes = try FileManager.default.attributesOfItem(atPath: sourceURL.path)
        let envelope = CacheEnvelope(
            sourcePath: sourceURL.path,
            fileSize: attributes[.size] as? UInt64 ?? 0,
            modificationDate: attributes[.modificationDate] as? Date ?? .distantPast,
            export: export
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(envelope)
        try data.write(to: cacheURL, options: .atomic)
    }

    private func cacheFileURL(for sourceURL: URL) throws -> URL {
        let cachesDirectory = try FileManager.default.url(
            for: .cachesDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let digest = SHA256.hash(data: Data(sourceURL.path.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        return cachesDirectory
            .appendingPathComponent("RCSOneRosterJSONParser", isDirectory: true)
            .appendingPathComponent("\(name).json")
    }
}
