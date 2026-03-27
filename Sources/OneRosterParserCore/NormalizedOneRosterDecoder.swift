import Foundation

public enum NormalizedOneRosterError: LocalizedError {
    case unsupportedFormat(OneRosterFormat)
    case userNotFound(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let format):
            return "The file format '\(format.rawValue)' does not match the normalized OneRoster export schema."
        case .userNotFound(let identifier):
            return "No user matched identifier '\(identifier)'."
        }
    }
}

public struct NormalizedOneRosterDecoder: Sendable {
    private let decoder: JSONDecoder

    public init(decoder: JSONDecoder = JSONDecoder()) {
        self.decoder = decoder
    }

    public func decode(from file: OneRosterFile) throws -> NormalizedOneRosterExport {
        guard file.format == .normalizedOneRosterExport else {
            throw NormalizedOneRosterError.unsupportedFormat(file.format)
        }

        return NormalizedOneRosterExport(
            accounts: try decodeCollection("accounts", from: file),
            admins: try decodeCollection("admins", from: file),
            courses: try decodeCollection("courses", from: file),
            enrollments: try decodeCollection("enrollments", from: file),
            invalidCourses: try decodeCollection("invalidCourses", from: file),
            invalidEnrollments: try decodeCollection("invalidEnrollments", from: file),
            invalidSections: try decodeCollection("invalidSections", from: file),
            invalidUsers: try decodeCollection("invalidUsers", from: file),
            observers: try decodeCollection("observers", from: file),
            sections: try decodeCollection("sections", from: file),
            terms: try decodeCollection("terms", from: file),
            users: try decodeCollection("users", from: file)
        )
    }

    public func collatedUserReport(identifier: String, from file: OneRosterFile) throws -> CollatedUserReport {
        let export = try decode(from: file)
        let resolver = NormalizedOneRosterResolver(export: export)
        return try resolver.collatedUserReport(identifier: identifier)
    }

    private func decodeCollection<T: Decodable>(_ collectionName: String, from file: OneRosterFile) throws -> [T] {
        try file.records(in: collectionName).map { record in
            let data = try JSONEncoder().encode(record.fields)
            return try decoder.decode(T.self, from: data)
        }
    }
}

public struct NormalizedOneRosterResolver: Sendable {
    public let index: IndexedNormalizedOneRoster?
    public let export: NormalizedOneRosterExport

    public init(index: IndexedNormalizedOneRoster? = nil, export: NormalizedOneRosterExport) {
        self.index = index
        self.export = export
    }

    public init(index: IndexedNormalizedOneRoster) {
        self.index = index
        self.export = index.export
    }

    public func collatedUserReport(identifier: String) throws -> CollatedUserReport {
        let users = index?.export.users ?? export.users
        guard let user = users.first(where: { userMatches($0, identifier: identifier) }) else {
            throw NormalizedOneRosterError.userNotFound(identifier)
        }

        let enrollments = index?.enrollmentsByUserID[user.userID] ?? export.enrollments.filter { $0.userID == user.userID }
        let sectionsByID = index?.sectionsByID ?? Dictionary(uniqueKeysWithValues: export.sections.map { ($0.sectionID, $0) })
        let coursesByID = index?.coursesByID ?? Dictionary(uniqueKeysWithValues: export.courses.map { ($0.courseID, $0) })
        let accountsByID = index?.accountsByID ?? Dictionary(uniqueKeysWithValues: export.accounts.map { ($0.accountID, $0) })
        let allSections = index?.export.sections ?? export.sections

        let collatedEnrollments = enrollments.map { enrollment in
            let section = sectionsByID[enrollment.sectionID]
            let course = section.flatMap { section in
                section.courseID.flatMap { coursesByID[$0] }
            }
            let school = section?.internalData?.school ?? section?.original?.fields["school"]?.objectValue?["sourcedId"]?.stringValue.flatMap { accountsByID[$0] }
            let terms = section?.internalData?.terms ?? []

            return CollatedEnrollment(
                enrollment: enrollment,
                section: section,
                course: course,
                school: school,
                terms: terms
            )
        }

        let teachingAssignments = allSections.compactMap { section -> TeachingAssignment? in
            guard let assignments = section.internalData?.primaryTeachers else { return nil }
            guard let match = assignments.first(where: { assignment in
                guard let assignedUser = assignment.user else { return false }
                return userMatches(assignedUser, identifier: identifier) || assignedUser.userID == user.userID
            }) else {
                return nil
            }

            let course = section.courseID.flatMap { coursesByID[$0] }
            let school = section.internalData?.school
            let terms = section.internalData?.terms ?? []

            return TeachingAssignment(
                section: section,
                course: course,
                school: school,
                teacherEnrollment: match.enrollment,
                terms: terms
            )
        }

        let sections = deduplicate(collatedEnrollments.compactMap(\.section) + teachingAssignments.map(\.section), by: \.sectionID)
        let courses = deduplicate(collatedEnrollments.compactMap(\.course) + teachingAssignments.compactMap(\.course), by: \.courseID)
        let schools = deduplicate(collatedEnrollments.compactMap(\.school) + teachingAssignments.compactMap(\.school), by: \.accountID)
        let terms = deduplicate(
            collatedEnrollments.flatMap(\.terms) + teachingAssignments.flatMap(\.terms),
            by: \.termID
        )

        var roleSummary = Set(enrollments.compactMap(\.role))
        for role in user.original?.fields["roles"]?.arrayValue ?? [] {
            if let roleName = role.objectValue?["role"]?.stringValue {
                roleSummary.insert(roleName)
            }
        }

        return CollatedUserReport(
            user: user,
            originalUser: user.original,
            roleSummary: roleSummary.sorted(),
            enrollments: collatedEnrollments.sorted { lhs, rhs in
                (lhs.section?.name ?? lhs.enrollment.sectionID) < (rhs.section?.name ?? rhs.enrollment.sectionID)
            },
            sections: sections.sorted { ($0.name ?? $0.sectionID) < ($1.name ?? $1.sectionID) },
            courses: courses.sorted { ($0.longName ?? $0.shortName ?? $0.courseID) < ($1.longName ?? $1.shortName ?? $1.courseID) },
            schools: schools.sorted { $0.name < $1.name },
            terms: terms.sorted { ($0.startDate ?? "") < ($1.startDate ?? "") },
            teachingAssignments: teachingAssignments.sorted { ($0.section.name ?? $0.section.sectionID) < ($1.section.name ?? $1.section.sectionID) }
        )
    }

    func deduplicate<T, Key: Hashable>(_ values: [T], by keyPath: KeyPath<T, Key>) -> [T] {
        var seen = Set<Key>()
        var result: [T] = []

        for value in values {
            let key = value[keyPath: keyPath]
            if seen.insert(key).inserted {
                result.append(value)
            }
        }

        return result
    }

    func userMatches(_ user: NormalizedUser, identifier: String) -> Bool {
        let originalFields = user.original?.fields ?? [:]
        let candidateValues = [
            user.userID,
            user.loginID,
            user.email,
            originalFields["sourcedId"]?.stringValue,
            originalFields["username"]?.stringValue,
            originalFields["identifier"]?.stringValue,
            originalFields["userMasterIdentifier"]?.stringValue,
            originalFields["email"]?.stringValue,
            originalFields["metadata"]?.objectValue?["ic.legacySourcedId"]?.stringValue,
        ]

        if candidateValues.compactMap({ $0 }).contains(identifier) {
            return true
        }

        let userIDs = originalFields["userIds"]?.arrayValue ?? []
        return userIDs.contains { value in
            value.objectValue?["identifier"]?.stringValue == identifier
        }
    }
}
