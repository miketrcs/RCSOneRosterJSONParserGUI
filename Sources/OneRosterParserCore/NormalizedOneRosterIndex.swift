import Foundation

public struct IndexedNormalizedOneRoster: Sendable {
    public struct UserSearchDocument: Sendable {
        public let result: UserSearchResult
        public let haystacks: [String]
    }

    public struct SectionSearchDocument: Sendable {
        public let result: SectionSearchResult
        public let haystacks: [String]
    }

    public struct CourseSearchDocument: Sendable {
        public let result: CourseSearchResult
        public let haystacks: [String]
        public let normalizedSchoolName: String
    }

    public let export: NormalizedOneRosterExport

    public let accountsByID: [String: NormalizedAccount]
    public let usersByID: [String: NormalizedUser]
    public let coursesByID: [String: NormalizedCourse]
    public let sectionsByID: [String: NormalizedSection]
    public let enrollmentsByUserID: [String: [NormalizedEnrollment]]
    public let enrollmentsBySectionID: [String: [NormalizedEnrollment]]
    public let sectionsByCourseID: [String: [NormalizedSection]]
    public let coursesBySchoolName: [String]
    public let deletedUserIDs: Set<String>
    public let deletedSectionIDs: Set<String>
    public let deletedCourseIDs: Set<String>

    public let studentSearchDocuments: [UserSearchDocument]
    public let teacherSearchDocuments: [UserSearchDocument]
    public let allUserSearchDocuments: [UserSearchDocument]
    public let sectionSearchDocuments: [SectionSearchDocument]
    public let courseSearchDocuments: [CourseSearchDocument]

    public init(export: NormalizedOneRosterExport) {
        let accountsByID = Dictionary(uniqueKeysWithValues: export.accounts.map { ($0.accountID, $0) })
        let usersByID = Dictionary(uniqueKeysWithValues: export.users.map { ($0.userID, $0) })
        let coursesByID = Dictionary(uniqueKeysWithValues: export.courses.map { ($0.courseID, $0) })
        let sectionsByID = Dictionary(uniqueKeysWithValues: export.sections.map { ($0.sectionID, $0) })
        let enrollmentsByUserID = Dictionary(grouping: export.enrollments, by: \.userID)
        let enrollmentsBySectionID = Dictionary(grouping: export.enrollments, by: \.sectionID)
        let sectionsByCourseID = Dictionary(grouping: export.sections.filter { $0.courseID != nil }, by: { $0.courseID! })
        let deletedEnrollments = export.enrollments.filter { ($0.status ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "deleted" }
        let deletedUserIDs = Set(deletedEnrollments.map(\.userID))
        let deletedSectionIDs = Set(deletedEnrollments.map(\.sectionID))
        let deletedCourseIDs = Set(
            deletedSectionIDs.compactMap { sectionID in
                sectionsByID[sectionID]?.courseID
            }
        )

        let resolver = NormalizedOneRosterResolver(index: nil, export: export)

        let allUserSearchDocuments = export.users.map { user in
            let result = resolver.makeSearchResult(for: user)
            let haystacks = resolver.searchFields(for: user)
            return UserSearchDocument(result: result, haystacks: haystacks)
        }
        let studentSearchDocuments = allUserSearchDocuments.filter { $0.result.roles.contains("student") }
        let teacherSearchDocuments = allUserSearchDocuments.filter { $0.result.roles.contains("teacher") }

        let sectionSearchDocuments = export.sections.map { section in
            let course = section.courseID.flatMap { coursesByID[$0] }
            let school = section.internalData?.school
            let teachers: [String] = section.internalData?.primaryTeachers?.compactMap { assignment in
                let name = [assignment.user?.firstName, assignment.user?.lastName]
                    .compactMap { $0 }
                    .joined(separator: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return name.isEmpty ? nil : name
            } ?? []
            let terms = section.internalData?.terms?.compactMap(\.name) ?? []
            let result = SectionSearchResult(
                sectionID: section.sectionID,
                name: section.name ?? section.sectionID,
                courseName: course?.longName ?? course?.shortName,
                schoolName: school?.name,
                teacherNames: teachers,
                termNames: terms,
                status: section.status
            )
            let haystacks = [
                result.sectionID,
                result.name,
                result.courseName,
                result.schoolName,
                result.status,
            ].compactMap { $0 } + teachers + terms
            return SectionSearchDocument(result: result, haystacks: haystacks)
        }

        let courseSearchDocuments = export.courses.map { course in
            let sections = sectionsByCourseID[course.courseID] ?? []
            let school = course.accountID.flatMap { accountsByID[$0] }
            let teacherNames = resolver.deduplicateValues(
                sections.flatMap { section in
                    (section.internalData?.primaryTeachers ?? []).compactMap { assignment in
                        let teacherName = [assignment.user?.firstName, assignment.user?.lastName]
                            .compactMap { $0 }
                            .joined(separator: " ")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        return teacherName.isEmpty ? nil : teacherName
                    }
                },
                by: \.self
            ).sorted()
            let result = CourseSearchResult(
                courseID: course.courseID,
                shortName: course.shortName,
                longName: course.longName,
                schoolName: school?.name,
                status: course.status,
                sectionCount: sections.count,
                teacherNames: teacherNames
            )
            let haystacks = [
                result.courseID,
                result.shortName,
                result.longName,
                result.schoolName,
                result.status,
            ].compactMap { $0 } + teacherNames
            return CourseSearchDocument(
                result: result,
                haystacks: haystacks,
                normalizedSchoolName: resolver.normalizedSearchToken(result.schoolName)
            )
        }

        let coursesBySchoolName = Array(Set(courseSearchDocuments.compactMap(\.result.schoolName))).sorted()

        self.export = export
        self.accountsByID = accountsByID
        self.usersByID = usersByID
        self.coursesByID = coursesByID
        self.sectionsByID = sectionsByID
        self.enrollmentsByUserID = enrollmentsByUserID
        self.enrollmentsBySectionID = enrollmentsBySectionID
        self.sectionsByCourseID = sectionsByCourseID
        self.coursesBySchoolName = coursesBySchoolName
        self.deletedUserIDs = deletedUserIDs
        self.deletedSectionIDs = deletedSectionIDs
        self.deletedCourseIDs = deletedCourseIDs
        self.studentSearchDocuments = studentSearchDocuments
        self.teacherSearchDocuments = teacherSearchDocuments
        self.allUserSearchDocuments = allUserSearchDocuments
        self.sectionSearchDocuments = sectionSearchDocuments
        self.courseSearchDocuments = courseSearchDocuments
    }
}
