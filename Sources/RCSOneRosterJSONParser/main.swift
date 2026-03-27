import Foundation
import OneRosterParserCore

@main
struct RCSOneRosterJSONParser {
    static func main() {
        do {
            let options = try CLIOptions(arguments: Array(CommandLine.arguments.dropFirst()))
            let parser = OneRosterParser()
            let rosterFile = try parser.parseFile(at: options.inputPath)

            if let userIdentifier = options.user {
                try printCollatedUser(identifier: userIdentifier, from: rosterFile)
            } else if let collectionName = options.collection {
                try printCollection(named: collectionName, from: rosterFile, limit: options.limit)
            } else {
                printSummary(for: rosterFile, inputPath: options.inputPath)
            }
        } catch {
            fputs("Error: \(error.localizedDescription)\n", stderr)
            fputs(CLIOptions.usage, stderr)
            exit(1)
        }
    }

    private static func printSummary(for rosterFile: OneRosterFile, inputPath: String) {
        print("Parsed file: \(inputPath)")
        print("Detected format: \(rosterFile.format.rawValue)")
        if let version = rosterFile.manifest?.version {
            print("Manifest version: \(version)")
        }

        print("Collections:")
        for name in rosterFile.collectionNames {
            print("  \(name): \(rosterFile.records(in: name).count)")
        }

        if !rosterFile.extraTopLevelValues.isEmpty {
            print("Other top-level keys: \(rosterFile.extraTopLevelValues.keys.sorted().joined(separator: ", "))")
        }
    }

    private static func printCollection(named name: String, from rosterFile: OneRosterFile, limit: Int) throws {
        let records = rosterFile.records(in: name)
        guard !records.isEmpty else {
            throw OneRosterParserError.collectionNotFound(name)
        }

        print("Collection '\(name)' contains \(records.count) record(s).")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        for (index, record) in records.prefix(limit).enumerated() {
            let data = try encoder.encode(record)
            let text = String(decoding: data, as: UTF8.self)
            print("--- Record \(index + 1) ---")
            print(text)
        }
    }

    private static func printCollatedUser(identifier: String, from rosterFile: OneRosterFile) throws {
        let decoder = NormalizedOneRosterDecoder()
        let report = try decoder.collatedUserReport(identifier: identifier, from: rosterFile)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(report)
        print(String(decoding: data, as: UTF8.self))
    }
}

private struct CLIOptions {
    let inputPath: String
    let collection: String?
    let user: String?
    let limit: Int

    static let usage = """
    Usage:
      RCSOneRosterJSONParser <path-to-json> [--collection <name>] [--limit <count>]
      RCSOneRosterJSONParser <path-to-json> --user <user-id|login-id|email>

    Examples:
      RCSOneRosterJSONParser ./Fixtures/sample-oneroster.json
      RCSOneRosterJSONParser ./Fixtures/sample-oneroster.json --collection users --limit 2
      RCSOneRosterJSONParser /path/to/export.json --user 49746

    """

    init(arguments: [String]) throws {
        guard !arguments.isEmpty else {
            throw CLIError.invalidArguments("Missing JSON file path.")
        }

        var inputPath: String?
        var collection: String?
        var user: String?
        var limit = 3
        var index = 0

        while index < arguments.count {
            let argument = arguments[index]

            switch argument {
            case "--collection":
                index += 1
                guard index < arguments.count else {
                    throw CLIError.invalidArguments("Expected a collection name after --collection.")
                }
                collection = arguments[index]
            case "--user":
                index += 1
                guard index < arguments.count else {
                    throw CLIError.invalidArguments("Expected a user identifier after --user.")
                }
                user = arguments[index]
            case "--limit":
                index += 1
                guard index < arguments.count, let parsedLimit = Int(arguments[index]), parsedLimit > 0 else {
                    throw CLIError.invalidArguments("Expected a positive integer after --limit.")
                }
                limit = parsedLimit
            default:
                if inputPath == nil {
                    inputPath = argument
                } else {
                    throw CLIError.invalidArguments("Unexpected argument: \(argument)")
                }
            }

            index += 1
        }

        guard let inputPath else {
            throw CLIError.invalidArguments("Missing JSON file path.")
        }

        self.inputPath = inputPath
        self.collection = collection
        self.user = user
        self.limit = limit
    }
}

private enum CLIError: LocalizedError {
    case invalidArguments(String)

    var errorDescription: String? {
        switch self {
        case .invalidArguments(let message):
            message
        }
    }
}
