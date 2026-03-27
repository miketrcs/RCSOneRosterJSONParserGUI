import Foundation

public struct NormalizedDatasetSummary: Equatable, Sendable {
    public let accountCount: Int
    public let courseCount: Int
    public let sectionCount: Int
    public let termCount: Int
    public let userCount: Int
    public let enrollmentCount: Int
    public let activeUserCount: Int
    public let activeEnrollmentCount: Int
    public let studentCount: Int
    public let teacherCount: Int
    public let observerCount: Int
}

public struct UserSearchResult: Identifiable, Equatable, Sendable {
    public let userID: String
    public let loginID: String?
    public let email: String?
    public let firstName: String?
    public let lastName: String?
    public let status: String?
    public let roles: [String]
    public let gradeLevels: [String]

    public var id: String { userID }

    public var displayName: String {
        let name = [firstName, lastName]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return name.isEmpty ? (loginID ?? email ?? userID) : name
    }

    public var subtitle: String {
        let parts = [loginID, email].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.joined(separator: " • ")
    }
}

public struct CourseSectionRoster: Equatable, Sendable {
    public let section: NormalizedSection
    public let school: NormalizedAccount?
    public let terms: [NormalizedTerm]
    public let teachers: [NormalizedUser]
    public let students: [NormalizedUser]
}

public struct SectionSearchResult: Identifiable, Equatable, Sendable {
    public let sectionID: String
    public let name: String
    public let courseName: String?
    public let schoolName: String?
    public let teacherNames: [String]
    public let termNames: [String]
    public let status: String?

    public var id: String { sectionID }
}

public struct CourseSearchResult: Identifiable, Equatable, Sendable {
    public let courseID: String
    public let shortName: String?
    public let longName: String?
    public let schoolName: String?
    public let status: String?
    public let sectionCount: Int
    public let teacherNames: [String]

    public var id: String { courseID }

    public var displayName: String {
        longName ?? shortName ?? courseID
    }
}

public struct SectionDetailReport: Equatable, Sendable {
    public let section: NormalizedSection
    public let course: NormalizedCourse?
    public let school: NormalizedAccount?
    public let terms: [NormalizedTerm]
    public let primaryTeachers: [NormalizedUser]
    public let enrollments: [NormalizedEnrollment]
    public let studentCount: Int
    public let teacherCount: Int
}

public struct CourseDetailReport: Equatable, Sendable {
    public let course: NormalizedCourse
    public let school: NormalizedAccount?
    public let sections: [NormalizedSection]
    public let rosters: [CourseSectionRoster]
    public let availableTerms: [NormalizedTerm]
    public let activeSections: Int
    public let totalEnrollments: Int
    public let studentEnrollments: Int
    public let teacherEnrollments: Int
}

public extension NormalizedOneRosterResolver {
    func datasetSummary() -> NormalizedDatasetSummary {
        let sourceExport = index?.export ?? export
        let activeUsers = sourceExport.users.filter { normalizedStatus($0.status) == "active" }
        let activeEnrollments = sourceExport.enrollments.filter { normalizedStatus($0.status) == "active" }
        let roles = sourceExport.users.flatMap(userRoles)

        return NormalizedDatasetSummary(
            accountCount: sourceExport.accounts.count,
            courseCount: sourceExport.courses.count,
            sectionCount: sourceExport.sections.count,
            termCount: sourceExport.terms.count,
            userCount: sourceExport.users.count,
            enrollmentCount: sourceExport.enrollments.count,
            activeUserCount: activeUsers.count,
            activeEnrollmentCount: activeEnrollments.count,
            studentCount: roles.filter { $0 == "student" }.count,
            teacherCount: roles.filter { $0 == "teacher" }.count,
            observerCount: roles.filter { $0 == "observer" }.count
        )
    }

    func searchUsers(query: String, limit: Int = 250) -> [UserSearchResult] {
        let needle = normalizedSearchToken(query)
        let documents: [IndexedNormalizedOneRoster.UserSearchDocument] = index?.allUserSearchDocuments ?? export.users.map { user in
            IndexedNormalizedOneRoster.UserSearchDocument(
                result: makeSearchResult(for: user),
                haystacks: searchFields(for: user)
            )
        }
        guard !needle.isEmpty else {
            return documents
                .prefix(limit)
                .map { $0.result }
        }

        return documents
            .compactMap { document -> (Int, UserSearchResult)? in
                let score = scoreMatch(needle: needle, haystacks: document.haystacks)
                guard score > 0 else { return nil }
                return (score, document.result)
            }
            .sorted { (lhs: (Int, UserSearchResult), rhs: (Int, UserSearchResult)) in
                if lhs.0 != rhs.0 { return lhs.0 > rhs.0 }
                return lhs.1.displayName.localizedCaseInsensitiveCompare(rhs.1.displayName) == .orderedAscending
            }
            .prefix(limit)
            .map { $0.1 }
    }

    func searchTeachers(query: String, limit: Int = 250) -> [UserSearchResult] {
        let needle = normalizedSearchToken(query)
        let documents = index?.teacherSearchDocuments ?? indexFallbackUserDocuments(role: "teacher")
        return searchUsers(from: documents, query: needle, limit: limit)
    }

    func searchStudents(query: String, limit: Int = 250) -> [UserSearchResult] {
        let needle = normalizedSearchToken(query)
        let documents = index?.studentSearchDocuments ?? indexFallbackUserDocuments(role: "student")
        return searchUsers(from: documents, query: needle, limit: limit)
    }

    func searchSections(query: String, limit: Int = 250) -> [SectionSearchResult] {
        let needle = normalizedSearchToken(query)
        let documents = index?.sectionSearchDocuments ?? []
        let results = documents.compactMap { document -> (Int, SectionSearchResult)? in
            let score = needle.isEmpty ? 1 : scoreMatch(needle: needle, haystacks: document.haystacks)
            guard score > 0 else { return nil }
            return (score, document.result)
        }

        return results
            .sorted { lhs, rhs in
                if lhs.0 != rhs.0 { return lhs.0 > rhs.0 }
                return lhs.1.name.localizedCaseInsensitiveCompare(rhs.1.name) == .orderedAscending
            }
            .prefix(limit)
            .map(\.1)
    }

    func searchCourses(query: String, schoolName: String? = nil, limit: Int = 250) -> [CourseSearchResult] {
        let tokens = normalizedSearchTokens(query)
        let normalizedSchoolFilter = normalizedSearchToken(schoolName)
        let documents = index?.courseSearchDocuments ?? []

        let results = documents.compactMap { document -> (Int, CourseSearchResult)? in
            if !normalizedSchoolFilter.isEmpty {
                guard document.normalizedSchoolName == normalizedSchoolFilter else { return nil }
            }

            let score = tokens.isEmpty ? 1 : scoreMatch(tokens: tokens, haystacks: document.haystacks)
            guard score > 0 else { return nil }
            return (score, document.result)
        }

        return results
            .sorted { lhs, rhs in
                if lhs.0 != rhs.0 { return lhs.0 > rhs.0 }
                return lhs.1.displayName.localizedCaseInsensitiveCompare(rhs.1.displayName) == .orderedAscending
            }
            .prefix(limit)
            .map(\.1)
    }

    func collatedUserReport(forUserID userID: String) throws -> CollatedUserReport {
        try collatedUserReport(identifier: userID)
    }

    func sectionDetailReport(forSectionID sectionID: String) throws -> SectionDetailReport {
        guard let section = (index?.sectionsByID[sectionID] ?? export.sections.first(where: { $0.sectionID == sectionID })) else {
            throw NormalizedOneRosterError.userNotFound(sectionID)
        }

        let course = section.courseID.flatMap { index?.coursesByID[$0] } ?? export.courses.first(where: { $0.courseID == section.courseID })
        let school = section.internalData?.school
        let terms = section.internalData?.terms ?? []
        let teachers = section.internalData?.primaryTeachers?.compactMap(\.user) ?? []
        let enrollments = index?.enrollmentsBySectionID[sectionID] ?? export.enrollments.filter { $0.sectionID == sectionID }
        let studentCount = enrollments.filter { normalizedStatus($0.role) == "student" }.count
        let teacherCount = enrollments.filter { normalizedStatus($0.role) == "teacher" }.count

        return SectionDetailReport(
            section: section,
            course: course,
            school: school,
            terms: terms,
            primaryTeachers: teachers,
            enrollments: enrollments,
            studentCount: studentCount,
            teacherCount: teacherCount
        )
    }

    func courseDetailReport(forCourseID courseID: String) throws -> CourseDetailReport {
        guard let course = (index?.coursesByID[courseID] ?? export.courses.first(where: { $0.courseID == courseID })) else {
            throw NormalizedOneRosterError.userNotFound(courseID)
        }

        let sections = index?.sectionsByCourseID[courseID] ?? export.sections.filter { $0.courseID == courseID }
        let activeSections = sections.filter { normalizedStatus($0.status) == "active" }.count
        let enrollments = sections.flatMap { section in
            index?.enrollmentsBySectionID[section.sectionID] ?? export.enrollments.filter { $0.sectionID == section.sectionID }
        }
        let usersByID = index?.usersByID ?? Dictionary(uniqueKeysWithValues: export.users.map { ($0.userID, $0) })
        let school = course.accountID.flatMap { accountID in index?.accountsByID[accountID] } ?? course.accountID.flatMap { accountID in
            export.accounts.first(where: { $0.accountID == accountID })
        }
        var rosters: [CourseSectionRoster] = []
        rosters.reserveCapacity(sections.count)

        for section in sections {
            let sectionEnrollments = enrollments.filter { $0.sectionID == section.sectionID }
            let teacherUsersFromAssignments = section.internalData?.primaryTeachers?.compactMap(\.user) ?? []
            let teacherUsersFromEnrollments = sectionEnrollments
                .filter { normalizedStatus($0.role) == "teacher" }
                .compactMap { usersByID[$0.userID] }
            let studentUsers = sectionEnrollments
                .filter { normalizedStatus($0.role) == "student" }
                .compactMap { usersByID[$0.userID] }

            let dedupedTeachers = deduplicateValues(teacherUsersFromAssignments + teacherUsersFromEnrollments, by: \.userID)
                .sorted { $0.displayName < $1.displayName }
            let dedupedStudents = deduplicateValues(studentUsers, by: \.userID)
                .sorted { $0.displayName < $1.displayName }
            let terms = section.internalData?.terms ?? []
            let roster = CourseSectionRoster(
                section: section,
                school: section.internalData?.school ?? school,
                terms: terms,
                teachers: dedupedTeachers,
                students: dedupedStudents
            )
            rosters.append(roster)
        }
        let allTerms = rosters.flatMap(\.terms)
        let availableTerms = deduplicateValues(allTerms, by: \.termID)
            .sorted { ($0.startDate ?? "", $0.name ?? "") < ($1.startDate ?? "", $1.name ?? "") }

        return CourseDetailReport(
            course: course,
            school: school,
            sections: sections.sorted { ($0.name ?? $0.sectionID) < ($1.name ?? $1.sectionID) },
            rosters: rosters.sorted { ($0.section.name ?? $0.section.sectionID) < ($1.section.name ?? $1.section.sectionID) },
            availableTerms: availableTerms,
            activeSections: activeSections,
            totalEnrollments: enrollments.count,
            studentEnrollments: enrollments.filter { normalizedStatus($0.role) == "student" }.count,
            teacherEnrollments: enrollments.filter { normalizedStatus($0.role) == "teacher" }.count
        )
    }

    func makeSearchResult(for user: NormalizedUser) -> UserSearchResult {
        UserSearchResult(
            userID: user.userID,
            loginID: user.loginID,
            email: user.email,
            firstName: user.firstName,
            lastName: user.lastName,
            status: user.status,
            roles: userRoles(for: user),
            gradeLevels: user.original?.fields["grades"]?.arrayValue?.compactMap(\.stringValue) ?? []
        )
    }

    func userRoles(for user: NormalizedUser) -> [String] {
        let roleValues = user.original?.fields["roles"]?.arrayValue ?? []
        let roles = roleValues.compactMap { $0.objectValue?["role"]?.stringValue?.lowercased() }
        return Array(Set(roles)).sorted()
    }

    func searchFields(for user: NormalizedUser) -> [String] {
        let originalFields = user.original?.fields ?? [:]
        let base: [String?] = [
            user.userID,
            user.loginID,
            user.email,
            user.firstName,
            user.lastName,
            [user.firstName, user.lastName].compactMap { $0 }.joined(separator: " "),
            originalFields["identifier"]?.stringValue,
            originalFields["userMasterIdentifier"]?.stringValue,
            originalFields["username"]?.stringValue,
            originalFields["metadata"]?.objectValue?["ic.legacySourcedId"]?.stringValue,
        ]

        let userIDValues = originalFields["userIds"]?.arrayValue?.compactMap {
            $0.objectValue?["identifier"]?.stringValue
        } ?? []

        return base.compactMap { $0 } + userIDValues
    }

    func scoreMatch(needle: String, haystacks: [String]) -> Int {
        var bestScore = 0
        for haystack in haystacks {
            let normalized = normalizedSearchToken(haystack)
            if normalized == needle {
                bestScore = max(bestScore, 100)
            } else if normalized.hasPrefix(needle) {
                bestScore = max(bestScore, 75)
            } else if normalized.contains(needle) {
                bestScore = max(bestScore, 50)
            }
        }
        return bestScore
    }

    func scoreMatch(tokens: [String], haystacks: [String]) -> Int {
        guard !tokens.isEmpty else { return 1 }

        var totalScore = 0
        for token in tokens {
            let tokenScore = scoreMatch(needle: token, haystacks: haystacks)
            guard tokenScore > 0 else { return 0 }
            totalScore += tokenScore
        }

        return totalScore
    }

    func normalizedSearchToken(_ value: String?) -> String {
        (value ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .lowercased()
    }

    func normalizedSearchTokens(_ value: String?) -> [String] {
        (value ?? "")
            .split(separator: ",")
            .map { normalizedSearchToken(String($0)) }
            .filter { !$0.isEmpty }
    }

    func normalizedStatus(_ value: String?) -> String {
        value?.lowercased() ?? ""
    }

    func deduplicateValues<T, Key: Hashable>(_ values: [T], by keyPath: KeyPath<T, Key>) -> [T] {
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
}

private extension NormalizedOneRosterResolver {
    func searchUsers(from documents: [IndexedNormalizedOneRoster.UserSearchDocument], query: String, limit: Int) -> [UserSearchResult] {
        guard !query.isEmpty else {
            return documents.prefix(limit).map(\.result)
        }

        return documents
            .compactMap { document -> (Int, UserSearchResult)? in
                let score = scoreMatch(needle: query, haystacks: document.haystacks)
                guard score > 0 else { return nil }
                return (score, document.result)
            }
            .sorted { lhs, rhs in
                if lhs.0 != rhs.0 { return lhs.0 > rhs.0 }
                return lhs.1.displayName.localizedCaseInsensitiveCompare(rhs.1.displayName) == .orderedAscending
            }
            .prefix(limit)
            .map(\.1)
    }

    func indexFallbackUserDocuments(role: String) -> [IndexedNormalizedOneRoster.UserSearchDocument] {
        export.users.compactMap { user in
            let result = makeSearchResult(for: user)
            guard result.roles.contains(role) else { return nil }
            return IndexedNormalizedOneRoster.UserSearchDocument(
                result: result,
                haystacks: searchFields(for: user)
            )
        }
    }
}

private extension NormalizedUser {
    var displayName: String {
        let combined = [firstName, lastName].compactMap { $0 }.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return combined.isEmpty ? (loginID ?? email ?? userID) : combined
    }
}
