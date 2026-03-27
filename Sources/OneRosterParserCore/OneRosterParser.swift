import Foundation

public enum OneRosterParserError: LocalizedError {
    case fileNotFound(String)
    case collectionNotFound(String)

    public var errorDescription: String? {
        switch self {
        case .fileNotFound(let path):
            "No file exists at path: \(path)"
        case .collectionNotFound(let name):
            "The collection '\(name)' was not found in the OneRoster file."
        }
    }
}

public struct OneRosterParser: Sendable {
    private let decoder: JSONDecoder

    public init(decoder: JSONDecoder = JSONDecoder()) {
        self.decoder = decoder
    }

    public func parseFile(at path: String) throws -> OneRosterFile {
        guard FileManager.default.fileExists(atPath: path) else {
            throw OneRosterParserError.fileNotFound(path)
        }

        let url = URL(fileURLWithPath: path)
        let data = try Data(contentsOf: url, options: [.mappedIfSafe])
        return try decoder.decode(OneRosterFile.self, from: data)
    }
}
