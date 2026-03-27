import Foundation

public struct OneRosterManifest: Codable, Equatable, Sendable {
    public let version: String?
    public let sourcingSystem: String?
    public let dataDescription: String?
    public let files: [String: JSONValue]?

    public init(
        version: String? = nil,
        sourcingSystem: String? = nil,
        dataDescription: String? = nil,
        files: [String: JSONValue]? = nil
    ) {
        self.version = version
        self.sourcingSystem = sourcingSystem
        self.dataDescription = dataDescription
        self.files = files
    }
}

public struct OneRosterRecord: Codable, Equatable, Sendable {
    public let fields: [String: JSONValue]

    public init(fields: [String: JSONValue]) {
        self.fields = fields
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.fields = try container.decode([String: JSONValue].self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(fields)
    }

    public var sourcedId: String? {
        fields["sourcedId"]?.stringValue
    }

    public var status: String? {
        fields["status"]?.stringValue
    }
}

public struct OneRosterFile: Codable, Equatable, Sendable {
    public let manifest: OneRosterManifest?
    public let metadata: [String: JSONValue]?
    public let collections: [String: [OneRosterRecord]]
    public let extraTopLevelValues: [String: JSONValue]

    public init(
        manifest: OneRosterManifest? = nil,
        metadata: [String: JSONValue]? = nil,
        collections: [String: [OneRosterRecord]] = [:],
        extraTopLevelValues: [String: JSONValue] = [:]
    ) {
        self.manifest = manifest
        self.metadata = metadata
        self.collections = collections
        self.extraTopLevelValues = extraTopLevelValues
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DynamicCodingKey.self)
        var manifest: OneRosterManifest?
        var metadata: [String: JSONValue]?
        var collections: [String: [OneRosterRecord]] = [:]
        var extraTopLevelValues: [String: JSONValue] = [:]

        for key in container.allKeys {
            switch key.stringValue {
            case "manifest":
                manifest = try container.decodeIfPresent(OneRosterManifest.self, forKey: key)
            case "metadata":
                metadata = try container.decodeIfPresent([String: JSONValue].self, forKey: key)
            default:
                let value = try container.decode(JSONValue.self, forKey: key)
                if let array = value.arrayValue {
                    let records = array.compactMap { element -> OneRosterRecord? in
                        guard let object = element.objectValue else { return nil }
                        return OneRosterRecord(fields: object)
                    }

                    if records.count == array.count {
                        collections[key.stringValue] = records
                    } else {
                        extraTopLevelValues[key.stringValue] = value
                    }
                } else {
                    extraTopLevelValues[key.stringValue] = value
                }
            }
        }

        self.manifest = manifest
        self.metadata = metadata
        self.collections = collections
        self.extraTopLevelValues = extraTopLevelValues
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: DynamicCodingKey.self)

        if let manifest {
            try container.encode(manifest, forKey: DynamicCodingKey("manifest"))
        }

        if let metadata {
            try container.encode(metadata, forKey: DynamicCodingKey("metadata"))
        }

        for (name, records) in collections.sorted(by: { $0.key < $1.key }) {
            try container.encode(records, forKey: DynamicCodingKey(name))
        }

        for (name, value) in extraTopLevelValues.sorted(by: { $0.key < $1.key }) {
            try container.encode(value, forKey: DynamicCodingKey(name))
        }
    }

    public var collectionNames: [String] {
        collections.keys.sorted()
    }

    public func records(in collectionName: String) -> [OneRosterRecord] {
        collections[collectionName] ?? []
    }

    public var format: OneRosterFormat {
        if manifest != nil {
            return .imsOneRoster
        }

        let normalizedCollections: Set<String> = [
            "accounts",
            "admins",
            "courses",
            "enrollments",
            "invalidCourses",
            "invalidEnrollments",
            "invalidSections",
            "invalidUsers",
            "observers",
            "sections",
            "terms",
            "users",
        ]

        if !collections.isEmpty && Set(collections.keys).isSubset(of: normalizedCollections) {
            return .normalizedOneRosterExport
        }

        return .genericJSONCollections
    }
}

public enum OneRosterFormat: String, Sendable {
    case imsOneRoster = "IMS OneRoster"
    case normalizedOneRosterExport = "Normalized OneRoster export"
    case genericJSONCollections = "Generic JSON collection export"
}

private struct DynamicCodingKey: CodingKey {
    let stringValue: String
    let intValue: Int?

    init(_ stringValue: String) {
        self.stringValue = stringValue
        self.intValue = nil
    }

    init?(stringValue: String) {
        self.init(stringValue)
    }

    init?(intValue: Int) {
        self.stringValue = String(intValue)
        self.intValue = intValue
    }
}
