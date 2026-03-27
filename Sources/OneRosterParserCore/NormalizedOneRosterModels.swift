import Foundation

public struct NormalizedOneRosterExport: Codable, Equatable, Sendable {
    public let accounts: [NormalizedAccount]
    public let admins: [NormalizedAdmin]
    public let courses: [NormalizedCourse]
    public let enrollments: [NormalizedEnrollment]
    public let invalidCourses: [NormalizedCourse]
    public let invalidEnrollments: [NormalizedEnrollment]
    public let invalidSections: [NormalizedSection]
    public let invalidUsers: [NormalizedUser]
    public let observers: [NormalizedObserver]
    public let sections: [NormalizedSection]
    public let terms: [NormalizedTerm]
    public let users: [NormalizedUser]

    public init(
        accounts: [NormalizedAccount],
        admins: [NormalizedAdmin],
        courses: [NormalizedCourse],
        enrollments: [NormalizedEnrollment],
        invalidCourses: [NormalizedCourse],
        invalidEnrollments: [NormalizedEnrollment],
        invalidSections: [NormalizedSection],
        invalidUsers: [NormalizedUser],
        observers: [NormalizedObserver],
        sections: [NormalizedSection],
        terms: [NormalizedTerm],
        users: [NormalizedUser]
    ) {
        self.accounts = accounts
        self.admins = admins
        self.courses = courses
        self.enrollments = enrollments
        self.invalidCourses = invalidCourses
        self.invalidEnrollments = invalidEnrollments
        self.invalidSections = invalidSections
        self.invalidUsers = invalidUsers
        self.observers = observers
        self.sections = sections
        self.terms = terms
        self.users = users
    }
}

public struct NormalizedAccount: Codable, Equatable, Sendable {
    public let accountID: String
    public let name: String
    public let parentAccountID: String?
    public let status: String?
    public let original: OneRosterRecord?

    enum CodingKeys: String, CodingKey {
        case accountID = "account_id"
        case name
        case parentAccountID = "parent_account_id"
        case status
        case original = "_original"
    }
}

public struct NormalizedAdmin: Codable, Equatable, Sendable {
    public let userID: String?
    public let accountID: String?
    public let status: String?
    public let original: OneRosterRecord?

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case accountID = "account_id"
        case status
        case original = "_original"
    }
}

public struct NormalizedCourse: Codable, Equatable, Sendable {
    public let courseID: String
    public let shortName: String?
    public let longName: String?
    public let status: String?
    public let accountID: String?
    public let original: OneRosterRecord?

    enum CodingKeys: String, CodingKey {
        case courseID = "course_id"
        case shortName = "short_name"
        case longName = "long_name"
        case status
        case accountID = "account_id"
        case original = "_original"
    }
}

public struct NormalizedEnrollment: Codable, Equatable, Sendable {
    public let userID: String
    public let sectionID: String
    public let role: String?
    public let status: String?
    public let original: OneRosterRecord?

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case sectionID = "section_id"
        case role
        case status
        case original = "_original"
    }
}

public struct NormalizedObserver: Codable, Equatable, Sendable {
    public let userID: String?
    public let observerID: String?
    public let status: String?
    public let original: OneRosterRecord?

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case observerID = "observer_id"
        case status
        case original = "_original"
    }
}

public struct NormalizedSection: Codable, Equatable, Sendable {
    public let sectionID: String
    public let courseID: String?
    public let name: String?
    public let status: String?
    public let original: OneRosterRecord?
    public let internalData: NormalizedSectionInternal?

    enum CodingKeys: String, CodingKey {
        case sectionID = "section_id"
        case courseID = "course_id"
        case name
        case status
        case original = "_original"
        case internalData = "_internal"
    }
}

public struct NormalizedSectionInternal: Codable, Equatable, Sendable {
    public let terms: [NormalizedTerm]?
    public let school: NormalizedAccount?
    public let primaryTeachers: [NormalizedTeacherAssignment]?
}

public struct NormalizedTeacherAssignment: Codable, Equatable, Sendable {
    public let user: NormalizedUser?
    public let enrollment: NormalizedEnrollment?
}

public struct NormalizedTerm: Codable, Equatable, Sendable {
    public let termID: String
    public let name: String?
    public let status: String?
    public let startDate: String?
    public let endDate: String?
    public let original: OneRosterRecord?

    enum CodingKeys: String, CodingKey {
        case termID = "term_id"
        case name
        case status
        case startDate = "start_date"
        case endDate = "end_date"
        case original = "_original"
    }
}

public struct NormalizedUser: Codable, Equatable, Sendable {
    public let userID: String
    public let loginID: String?
    public let firstName: String?
    public let lastName: String?
    public let email: String?
    public let status: String?
    public let original: OneRosterRecord?

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case loginID = "login_id"
        case firstName = "first_name"
        case lastName = "last_name"
        case email
        case status
        case original = "_original"
    }
}

public struct CollatedUserReport: Codable, Equatable, Sendable {
    public let user: NormalizedUser
    public let originalUser: OneRosterRecord?
    public let roleSummary: [String]
    public let enrollments: [CollatedEnrollment]
    public let sections: [NormalizedSection]
    public let courses: [NormalizedCourse]
    public let schools: [NormalizedAccount]
    public let terms: [NormalizedTerm]
    public let teachingAssignments: [TeachingAssignment]
}

public struct CollatedEnrollment: Codable, Equatable, Sendable {
    public let enrollment: NormalizedEnrollment
    public let section: NormalizedSection?
    public let course: NormalizedCourse?
    public let school: NormalizedAccount?
    public let terms: [NormalizedTerm]
}

public struct TeachingAssignment: Codable, Equatable, Sendable {
    public let section: NormalizedSection
    public let course: NormalizedCourse?
    public let school: NormalizedAccount?
    public let teacherEnrollment: NormalizedEnrollment?
    public let terms: [NormalizedTerm]
}
