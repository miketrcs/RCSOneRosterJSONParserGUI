import Foundation
import Testing
@testable import OneRosterParserCore

struct OneRosterParserTests {
    @Test
    func parsesSampleFixtureCollections() throws {
        let parser = OneRosterParser()
        let fixturePath = "/Users/mike/RCSOneRosterJSONParser/Fixtures/sample-oneroster.json"

        let file = try parser.parseFile(at: fixturePath)

        #expect(file.manifest?.version == "1.1")
        #expect(file.collectionNames == ["classes", "enrollments", "orgs", "users"])
        #expect(file.records(in: "users").count == 2)
        #expect(file.records(in: "users").first?.sourcedId == "user-1")
    }

    @Test
    func preservesNonCollectionTopLevelValues() throws {
        let parser = OneRosterParser()
        let fixturePath = "/Users/mike/RCSOneRosterJSONParser/Fixtures/sample-oneroster.json"

        let file = try parser.parseFile(at: fixturePath)

        #expect(file.extraTopLevelValues["status"]?.stringValue == "active")
    }

    @Test
    func detectsNormalizedExportFormat() throws {
        let parser = OneRosterParser()
        let fixturePath = "/Users/mike/RCSOneRosterJSONParser/Fixtures/sample-normalized-oneroster.json"

        let file = try parser.parseFile(at: fixturePath)

        #expect(file.format == .normalizedOneRosterExport)
        #expect(file.collectionNames == ["accounts", "admins", "courses", "enrollments", "invalidCourses", "invalidEnrollments", "invalidSections", "invalidUsers", "observers", "sections", "terms", "users"])
        #expect(file.records(in: "users").count == 1)
    }

    @Test
    func collatesNormalizedUserData() throws {
        let parser = OneRosterParser()
        let fixturePath = "/Users/mike/RCSOneRosterJSONParser/Fixtures/sample-normalized-oneroster.json"
        let file = try parser.parseFile(at: fixturePath)
        let decoder = NormalizedOneRosterDecoder()

        let report = try decoder.collatedUserReport(identifier: "12345", from: file)

        #expect(report.user.userID == "user-1")
        #expect(report.enrollments.count == 1)
        #expect(report.sections.count == 1)
        #expect(report.courses.first?.courseID == "course-1")
        #expect(report.schools.first?.accountID == "org-1")
        #expect(report.terms.first?.termID == "term-1")
    }

    @Test
    func matchesOriginalIdentifiersWhenCollatingUser() throws {
        let parser = OneRosterParser()
        let fixturePath = "/Users/mike/RCSOneRosterJSONParser/Fixtures/sample-normalized-oneroster.json"
        let file = try parser.parseFile(at: fixturePath)
        let decoder = NormalizedOneRosterDecoder()

        let report = try decoder.collatedUserReport(identifier: "6783851427", from: file)

        #expect(report.user.userID == "user-1")
    }
}
