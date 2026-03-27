import AppKit
import Foundation
import OneRosterParserCore

enum SearchScope: String, CaseIterable, Identifiable {
    case students = "Students"
    case teachers = "Teachers"
    case sections = "Sections"
    case courses = "Courses"

    var id: String { rawValue }

    var placeholder: String {
        switch self {
        case .students:
            return "Search students by name, login, email, UID, legacy ID..."
        case .teachers:
            return "Search teachers by name, login, email, or ID..."
        case .sections:
            return "Search sections by title, section ID, teacher, school..."
        case .courses:
            return "Search courses by title, teacher, school, or comma-separated combinations..."
        }
    }
}

enum SearchResultItem: Identifiable, Equatable {
    case user(UserSearchResult)
    case section(SectionSearchResult)
    case course(CourseSearchResult)

    var id: String {
        switch self {
        case .user(let item):
            return "user:\(item.id)"
        case .section(let item):
            return "section:\(item.id)"
        case .course(let item):
            return "course:\(item.id)"
        }
    }
}

enum DetailSelection: Equatable {
    case user(CollatedUserReport)
    case section(SectionDetailReport)
    case course(CourseDetailReport)
}

enum StatusVisibilityFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case currentOnly = "Current"
    case deletedOnly = "Deleted"

    var id: String { rawValue }
}

struct ScopeStatusSummary: Equatable {
    let total: Int
    let current: Int
    let deleted: Int
}

@MainActor
final class AppState: ObservableObject {
    @Published var selectedFileURL: URL?
    @Published var datasetSummary: NormalizedDatasetSummary?
    @Published var searchText = ""
    @Published var searchScope: SearchScope = .students
    @Published var selectedStatusFilter: StatusVisibilityFilter = .all
    @Published var selectedScheduleStatusFilter: ScheduleStatusFilter = .all
    @Published var selectedCourseSchoolFilter = "all"
    @Published private(set) var searchResults: [SearchResultItem] = []
    @Published private(set) var scopeStatusSummary = ScopeStatusSummary(total: 0, current: 0, deleted: 0)
    @Published var selectedItem: SearchResultItem?
    @Published var selectedDetail: DetailSelection?
    @Published var selectedCourseTermID = "all"
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var formatDescription = ""
    @Published var showingHelp = false
    @Published var showingAbout = false

    let output = OutputStore()

    private var resolver: NormalizedOneRosterResolver?
    private let cache = NormalizedOneRosterCache()
    private var searchDebounceTask: Task<Void, Never>?
    private var refreshResultsTask: Task<Void, Never>?
    private var savedSearchTextByScope: [SearchScope: String] = {
        Dictionary(uniqueKeysWithValues: SearchScope.allCases.map { ($0, "") })
    }()
    private var savedStatusFilterByScope: [SearchScope: StatusVisibilityFilter] = {
        Dictionary(uniqueKeysWithValues: SearchScope.allCases.map { ($0, .all) })
    }()

    var availableCourseSchools: [String] {
        guard let resolver else { return [] }
        let schools = resolver.export.courses.compactMap { course in
            resolver.export.accounts.first(where: { $0.accountID == course.accountID })?.name
        }
        return Array(Set(schools)).sorted()
    }

    func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canCreateDirectories = false

        if panel.runModal() == .OK, let url = panel.url {
            loadFile(url)
        }
    }

    func loadFile(_ url: URL) {
        isLoading = true
        errorMessage = nil
        output.clear()
        output.append("Opening \(url.path)")

        Task {
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    let export: NormalizedOneRosterExport
                    let formatDescription: String

                    if let cached = try NormalizedOneRosterCache().loadExport(for: url) {
                        export = cached
                        formatDescription = OneRosterFormat.normalizedOneRosterExport.rawValue + " (cached)"
                    } else {
                        let parser = OneRosterParser()
                        let file = try parser.parseFile(at: url.path)
                        let decoder = NormalizedOneRosterDecoder()
                        export = try decoder.decode(from: file)
                        formatDescription = file.format.rawValue
                        try NormalizedOneRosterCache().save(export: export, for: url)
                    }

                    let index = IndexedNormalizedOneRoster(export: export)
                    let resolver = NormalizedOneRosterResolver(index: index)
                    return (formatDescription, resolver, resolver.datasetSummary())
                }.value

                selectedFileURL = url
                formatDescription = result.0
                resolver = result.1
                datasetSummary = result.2
                isLoading = false
                output.append("Loaded normalized export successfully.")
                output.append("Users: \(result.2.userCount), Sections: \(result.2.sectionCount), Enrollments: \(result.2.enrollmentCount)")
                refreshSearchResults()
            } catch {
                isLoading = false
                errorMessage = error.localizedDescription
                output.append("Load failed: \(error.localizedDescription)")
            }
        }
    }

    func refreshSearchResults() {
        guard let resolver else {
            refreshResultsTask?.cancel()
            searchResults = []
            scopeStatusSummary = ScopeStatusSummary(total: 0, current: 0, deleted: 0)
            selectedItem = nil
            selectedDetail = nil
            return
        }

        let requestedScope = searchScope
        let requestedQuery = searchText
        let requestedStatusFilter = selectedStatusFilter
        let requestedSchoolFilter = selectedCourseSchoolFilter
        let previouslySelectedID = selectedItem?.id

        refreshResultsTask?.cancel()
        refreshResultsTask = Task { [weak self] in
            let computed = await Task.detached(priority: .userInitiated) { () -> (ScopeStatusSummary, [SearchResultItem]) in
                let unfilteredResults: [SearchResultItem]
                switch requestedScope {
                case .students:
                    unfilteredResults = resolver.searchStudents(query: requestedQuery, limit: 250).map(SearchResultItem.user)
                case .teachers:
                    unfilteredResults = resolver.searchTeachers(query: requestedQuery, limit: 250).map(SearchResultItem.user)
                case .sections:
                    unfilteredResults = resolver.searchSections(query: requestedQuery, limit: 250).map(SearchResultItem.section)
                case .courses:
                    let schoolFilter = requestedSchoolFilter == "all" ? nil : requestedSchoolFilter
                    unfilteredResults = resolver.searchCourses(query: requestedQuery, schoolName: schoolFilter, limit: 250).map(SearchResultItem.course)
                }

                let summary = ScopeStatusSummary(
                    total: unfilteredResults.count,
                    current: unfilteredResults.filter { item in
                        !Self.hasDeletedState(item, resolver: resolver)
                    }.count,
                    deleted: unfilteredResults.filter { item in
                        Self.hasDeletedState(item, resolver: resolver)
                    }.count
                )

                let filteredResults = unfilteredResults.filter { item in
                    switch requestedStatusFilter {
                    case .all:
                        return true
                    case .currentOnly:
                        return !Self.hasDeletedState(item, resolver: resolver)
                    case .deletedOnly:
                        return Self.hasDeletedState(item, resolver: resolver)
                    }
                }

                return (summary, filteredResults)
            }.value

            guard let self, !Task.isCancelled else { return }
            guard self.searchScope == requestedScope,
                  self.searchText == requestedQuery,
                  self.selectedStatusFilter == requestedStatusFilter,
                  self.selectedCourseSchoolFilter == requestedSchoolFilter else { return }

            self.scopeStatusSummary = computed.0
            self.searchResults = computed.1

            if let previouslySelectedID,
               let refreshed = computed.1.first(where: { $0.id == previouslySelectedID }) {
                self.selectedItem = refreshed
            } else {
                self.selectedItem = nil
                self.selectedDetail = nil
            }
        }
    }

    func loadDetail(for item: SearchResultItem) {
        guard let resolver else { return }
        selectedItem = item
        selectedCourseTermID = "all"
        selectedScheduleStatusFilter = .all
        errorMessage = nil

        switch item {
        case .user(let result):
            output.append("Loading user \(result.displayName) [\(result.userID)]")
        case .section(let result):
            output.append("Loading section \(result.name) [\(result.sectionID)]")
        case .course(let result):
            output.append("Loading course \(result.displayName) [\(result.courseID)]")
        }

        Task {
            do {
                let detail = try await Task.detached(priority: .userInitiated) { () throws -> DetailSelection in
                    switch item {
                    case .user(let result):
                        return DetailSelection.user(try resolver.collatedUserReport(forUserID: result.userID))
                    case .section(let result):
                        return DetailSelection.section(try resolver.sectionDetailReport(forSectionID: result.sectionID))
                    case .course(let result):
                        return DetailSelection.course(try resolver.courseDetailReport(forCourseID: result.courseID))
                    }
                }.value

                selectedDetail = detail

                switch detail {
                case .user(let report):
                    output.set(prettyPrintedRawUserJSON(for: report))
                case .section(let report):
                    output.append("Resolved section with \(report.studentCount) student enrollments and \(report.teacherCount) teacher enrollments.")
                case .course(let report):
                    output.append("Resolved course with \(report.sections.count) sections, \(report.teacherEnrollments) teacher enrollments, and \(report.studentEnrollments) student enrollments.")
                }
            } catch {
                errorMessage = error.localizedDescription
                output.append("Detail load failed: \(error.localizedDescription)")
            }
        }
    }

    func updateSearchText(_ newValue: String) {
        searchText = newValue
        savedSearchTextByScope[searchScope] = newValue
        scheduleSearchRefresh()
    }

    func changeScope(to newScope: SearchScope) {
        savedSearchTextByScope[searchScope] = searchText
        savedStatusFilterByScope[searchScope] = selectedStatusFilter
        searchScope = newScope
        searchText = savedSearchTextByScope[newScope] ?? ""
        selectedStatusFilter = savedStatusFilterByScope[newScope] ?? .all
        selectedItem = nil
        selectedDetail = nil
        refreshSearchResults()
    }

    func updateStatusFilter(_ newValue: StatusVisibilityFilter) {
        selectedStatusFilter = newValue
        savedStatusFilterByScope[searchScope] = newValue
        refreshSearchResults()
    }

    func updateCourseSchoolFilter(_ newValue: String) {
        selectedCourseSchoolFilter = newValue
        refreshSearchResults()
    }

    func itemHasDeletedState(_ item: SearchResultItem) -> Bool {
        guard let resolver else { return false }
        return Self.hasDeletedState(item, resolver: resolver)
    }

    func openCourseDetail(for course: NormalizedCourse) {
        guard let resolver else { return }
        selectedCourseTermID = "all"
        errorMessage = nil
        output.append("Opening course \(course.longName ?? course.shortName ?? course.courseID) [\(course.courseID)]")

        Task {
            do {
                let report = try await Task.detached(priority: .userInitiated) {
                    try resolver.courseDetailReport(forCourseID: course.courseID)
                }.value
                selectedDetail = .course(report)
                output.append("Resolved course with \(report.sections.count) sections, \(report.teacherEnrollments) teacher enrollments, and \(report.studentEnrollments) student enrollments.")
            } catch {
                errorMessage = error.localizedDescription
                output.append("Course load failed: \(error.localizedDescription)")
            }
        }
    }

    private func scheduleSearchRefresh() {
        searchDebounceTask?.cancel()
        searchDebounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            self?.refreshSearchResults()
        }
    }

    private func prettyPrintedRawUserJSON(for report: CollatedUserReport) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        if let original = report.user.original, let data = try? encoder.encode(original.fields) {
            return String(decoding: data, as: UTF8.self)
        }

        if let data = try? encoder.encode(report.user) {
            return String(decoding: data, as: UTF8.self)
        }

        return "Unable to render raw JSON for this user."
    }

    private nonisolated static func hasDeletedState(_ item: SearchResultItem, resolver: NormalizedOneRosterResolver) -> Bool {
        switch item {
        case .user(let result):
            if isDeletedStatus(result.status) {
                return true
            }
            if let index = resolver.index {
                return index.deletedUserIDs.contains(result.userID)
            }
            let enrollments = resolver.export.enrollments.filter { $0.userID == result.userID }
            return enrollments.contains { isDeletedStatus($0.status) }
        case .section(let result):
            if isDeletedStatus(result.status) {
                return true
            }
            if let index = resolver.index {
                return index.deletedSectionIDs.contains(result.sectionID)
            }
            let enrollments = resolver.export.enrollments.filter { $0.sectionID == result.sectionID }
            return enrollments.contains { isDeletedStatus($0.status) }
        case .course(let result):
            if isDeletedStatus(result.status) {
                return true
            }
            if let index = resolver.index {
                return index.deletedCourseIDs.contains(result.courseID)
            }
            let sections = resolver.export.sections.filter { $0.courseID == result.courseID }
            return sections.contains { section in
                let enrollments = resolver.export.enrollments.filter { $0.sectionID == section.sectionID }
                return enrollments.contains { isDeletedStatus($0.status) }
            }
        }
    }

    private nonisolated static func isDeletedStatus(_ value: String?) -> Bool {
        let normalized = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return normalized == "deleted" || normalized.contains("deleted")
    }
}
