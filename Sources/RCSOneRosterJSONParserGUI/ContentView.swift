import SwiftUI
import OneRosterParserCore

enum ScheduleStatusFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case current = "Current"
    case deleted = "Deleted"

    var id: String { rawValue }
}

struct ContentView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 280, ideal: 320, max: 380)
        } content: {
            resultsPane
                .navigationSplitViewColumnWidth(min: 280, ideal: 360, max: 460)
        } detail: {
            detailPane
        }
        .background(WindowAutosaveConfigurator())
        .sheet(isPresented: $appState.showingHelp) {
            CanvasJSONHelpView()
        }
        .sheet(isPresented: $appState.showingAbout) {
            CanvasJSONAboutView()
        }
    }

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                headerCard
                statsGrid
                scopeStatusGrid
                consolePane
            }
            .padding(16)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Canvas JSON Explorer")
                .font(.system(size: 22, weight: .semibold, design: .rounded))

            HStack(spacing: 10) {
                Button("Open JSON") {
                    appState.chooseFile()
                }
                .keyboardShortcut("o")
                .buttonStyle(.borderedProminent)

                Button("Help") {
                    appState.showingHelp = true
                }
                .buttonStyle(.bordered)

                if appState.isLoading {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            if let url = appState.selectedFileURL {
                Text(url.lastPathComponent)
                    .font(.subheadline.weight(.semibold))
                Text(url.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                Text(appState.formatDescription)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.blue)
            } else {
                Text("Choose a normalized OneRoster JSON export to inspect users, teachers, sections, courses, and summary stats.")
                    .foregroundStyle(.secondary)
            }

            if let errorMessage = appState.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var statsGrid: some View {
        Group {
            if let summary = appState.datasetSummary {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
                    CompactStatCard(title: "Users", value: "\(summary.userCount)")
                    CompactStatCard(title: "Teachers", value: "\(summary.teacherCount)")
                    CompactStatCard(title: "Students", value: "\(summary.studentCount)")
                    CompactStatCard(title: "Courses", value: "\(summary.courseCount)")
                    CompactStatCard(title: "Sections", value: "\(summary.sectionCount)")
                    CompactStatCard(title: "Enrollments", value: "\(summary.enrollmentCount)")
                    CompactStatCard(title: "Active Users", value: "\(summary.activeUserCount)")
                    CompactStatCard(title: "Terms", value: "\(summary.termCount)")
                }
            }
        }
    }

    private var scopeStatusGrid: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Current View")
                .font(.headline)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
                CompactStatCard(title: "Total", value: "\(appState.scopeStatusSummary.total)")
                CompactStatCard(title: "Current", value: "\(appState.scopeStatusSummary.current)")
                CompactStatCard(title: "Deleted", value: "\(appState.scopeStatusSummary.deleted)")
            }
        }
    }

    private var resultsPane: some View {
        VStack(spacing: 0) {
            Picker("Search Scope", selection: Binding(
                get: { appState.searchScope },
                set: { appState.changeScope(to: $0) }
            )) {
                ForEach(SearchScope.allCases) { scope in
                    Text(scope.rawValue).tag(scope)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.top, 16)

            TextField(appState.searchScope.placeholder, text: Binding(
                get: { appState.searchText },
                set: { appState.updateSearchText($0) }
            ))
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 16)
                .padding(.top, 16)

            if shouldShowBrowseStatusFilter {
                Picker("Status", selection: Binding(
                    get: { appState.selectedStatusFilter },
                    set: { appState.updateStatusFilter($0) }
                )) {
                    ForEach(StatusVisibilityFilter.allCases) { filter in
                        Text(filter.rawValue).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }

            if appState.searchScope == .courses {
                HStack(spacing: 12) {
                    Text("School")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Picker("School", selection: Binding(
                        get: { appState.selectedCourseSchoolFilter },
                        set: { appState.updateCourseSchoolFilter($0) }
                    )) {
                        Text("All Schools").tag("all")
                        ForEach(appState.availableCourseSchools, id: \.self) { school in
                            Text(school).tag(school)
                        }
                    }
                    .frame(maxWidth: 320, alignment: .leading)

                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                Text("Tip: separate course search terms with commas, like `Bright, English I` or `East Rutherford, Math`.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
            }

            Spacer()
                .frame(height: 12)

            List(appState.searchResults, selection: Binding(
                get: { appState.selectedItem?.id },
                set: { newValue in
                    guard let newValue,
                          let item = appState.searchResults.first(where: { $0.id == newValue })
                    else { return }
                    appState.loadDetail(for: item)
                }
            )) { item in
                resultRow(item)
                    .padding(.vertical, 4)
                    .tag(item.id)
            }
            .overlay {
                if appState.searchResults.isEmpty {
                    ContentUnavailableView(
                        "No Results",
                        systemImage: "magnifyingglass",
                        description: Text("Load a file or adjust the search terms.")
                    )
                }
            }
        }
    }

    private var shouldShowBrowseStatusFilter: Bool {
        appState.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && appState.selectedItem == nil
    }

    @ViewBuilder
    private func resultRow(_ item: SearchResultItem) -> some View {
        switch item {
        case .user(let result):
            VStack(alignment: .leading, spacing: 6) {
                Text(result.displayName)
                    .font(.headline)
                if !result.subtitle.isEmpty {
                    Text(result.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    if !result.roles.isEmpty {
                        Label(result.roles.joined(separator: ", "), systemImage: "person.2")
                    }
                    if !result.gradeLevels.isEmpty {
                        Label("Grade \(result.gradeLevels.joined(separator: ", "))", systemImage: "graduationcap")
                    }
                    if appState.itemHasDeletedState(item) {
                        Label("Has Deleted Schedule Entries", systemImage: "trash")
                    }
                }
                .font(.caption2)
                .foregroundStyle(appState.itemHasDeletedState(item) ? .orange : .secondary)
            }
        case .section(let result):
            VStack(alignment: .leading, spacing: 6) {
                Text(result.name)
                    .font(.headline)
                Text([result.courseName, result.schoolName].compactMap { $0 }.joined(separator: " • "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    if !result.teacherNames.isEmpty {
                        Label(result.teacherNames.prefix(2).joined(separator: ", "), systemImage: "person.crop.rectangle")
                    }
                    if !result.termNames.isEmpty {
                        Label(result.termNames.prefix(2).joined(separator: ", "), systemImage: "calendar")
                    }
                    if appState.itemHasDeletedState(item) {
                        Label("Has Deleted Enrollments", systemImage: "trash")
                    }
                }
                .font(.caption2)
                .foregroundStyle(appState.itemHasDeletedState(item) ? .orange : .secondary)
            }
        case .course(let result):
            VStack(alignment: .leading, spacing: 6) {
                Text(result.displayName)
                    .font(.headline)
                Text([result.courseID, result.schoolName].compactMap { $0 }.joined(separator: " • "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Text("\(result.sectionCount) sections")
                    if !result.teacherNames.isEmpty {
                        Text("Teachers: \(result.teacherNames.prefix(2).joined(separator: ", "))")
                    }
                    if appState.itemHasDeletedState(item) {
                        Text("Has Deleted Enrollments")
                    }
                }
                .font(.caption2)
                .foregroundStyle(appState.itemHasDeletedState(item) ? .orange : .secondary)
            }
        }
    }

    private var detailPane: some View {
        ScrollView {
            if let detail = appState.selectedDetail {
                VStack(alignment: .leading, spacing: 18) {
                    switch detail {
                    case .user(let report):
                        userSummary(report)
                    case .section(let report):
                        sectionSummary(report)
                    case .course(let report):
                        courseSummary(report)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ContentUnavailableView(
                    "No Item Selected",
                    systemImage: "sidebar.right",
                    description: Text("Choose a user, teacher, section, or course to view a cleaner summary.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func userSummary(_ report: CollatedUserReport) -> some View {
        let filteredEnrollments = filteredUserEnrollments(for: report)

        return VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Text([report.user.firstName, report.user.lastName].compactMap { $0 }.joined(separator: " "))
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                Text(report.user.email ?? report.user.loginID ?? report.user.userID)
                    .foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    CapsuleTag(text: "User ID \(report.user.userID)")
                    if let loginID = report.user.loginID {
                        CapsuleTag(text: "Login \(loginID)")
                    }
                    ForEach(report.roleSummary, id: \.self) { role in
                        CapsuleTag(text: role.capitalized)
                    }
                    if report.enrollments.contains(where: { enrollmentLooksDeleted($0.enrollment) }) {
                        CapsuleTag(text: "Has Deleted Schedule Entries")
                    }
                }
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 10)], spacing: 10) {
                StatCard(title: "Enrollments", value: "\(filteredEnrollments.count)")
                StatCard(title: "Sections", value: "\(report.sections.count)")
                StatCard(title: "Courses", value: "\(report.courses.count)")
                StatCard(title: "Schools", value: "\(report.schools.count)")
                StatCard(title: "Terms", value: "\(report.terms.count)")
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("Schedule")
                    .font(.title3.weight(.semibold))

                Picker("Schedule Status", selection: $appState.selectedScheduleStatusFilter) {
                    ForEach(ScheduleStatusFilter.allCases) { filter in
                        Text(filter.rawValue).tag(filter)
                    }
                }
                .pickerStyle(.segmented)

                if filteredEnrollments.isEmpty {
                    Text("No schedule entries matched the selected status filter.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(filteredEnrollments.enumerated()), id: \.offset) { _, item in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(item.section?.name ?? item.enrollment.sectionID)
                                .font(.headline)
                            if let course = item.course {
                                Button {
                                    appState.openCourseDetail(for: course)
                                } label: {
                                    HStack(spacing: 6) {
                                        Text(course.longName ?? course.shortName ?? course.courseID)
                                        Image(systemName: "arrow.up.right.square")
                                            .font(.caption)
                                    }
                                    .foregroundStyle(.blue)
                                }
                                .buttonStyle(.plain)
                            }
                            HStack(spacing: 10) {
                                CapsuleTag(text: item.enrollment.role?.capitalized ?? "Unknown Role")
                                CapsuleTag(text: item.school?.name ?? "Unknown School")
                                CapsuleTag(text: item.enrollment.status?.capitalized ?? "Unknown Status")
                            }
                            if enrollmentLooksDeleted(item.enrollment) {
                                Text(deletionMessage(for: item.enrollment))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.orange)
                            }
                            if !item.terms.isEmpty {
                                Text("Terms: \(item.terms.compactMap { $0.name }.joined(separator: ", "))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(enrollmentLooksDeleted(item.enrollment) ? Color.orange.opacity(0.10) : Color.secondary.opacity(0.08))
                        )
                    }
                }
            }
        }
    }

    private func sectionSummary(_ report: SectionDetailReport) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(report.section.name ?? report.section.sectionID)
                .font(.system(size: 28, weight: .bold, design: .rounded))
            Text(report.course?.longName ?? report.course?.shortName ?? report.section.sectionID)
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                CapsuleTag(text: "Section \(report.section.sectionID)")
                if let school = report.school?.name {
                    CapsuleTag(text: school)
                }
                CapsuleTag(text: report.section.status?.capitalized ?? "Unknown Status")
                if report.enrollments.contains(where: { enrollmentLooksDeleted($0) }) {
                    CapsuleTag(text: "Has Deleted Enrollments")
                }
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 10)], spacing: 10) {
                StatCard(title: "Students", value: "\(report.studentCount)")
                StatCard(title: "Teachers", value: "\(report.teacherCount)")
                StatCard(title: "Enrollments", value: "\(report.enrollments.count)")
                StatCard(title: "Terms", value: "\(report.terms.count)")
            }

            if !report.primaryTeachers.isEmpty {
                summaryList(
                    title: "Primary Teachers",
                    items: report.primaryTeachers.map { [$0.firstName, $0.lastName].compactMap { $0 }.joined(separator: " ") }
                )
            }

            if !report.terms.isEmpty {
                summaryList(title: "Terms", items: report.terms.compactMap(\.name))
            }
        }
    }

    private func courseSummary(_ report: CourseDetailReport) -> some View {
        let filteredRosters = filteredCourseRosters(for: report)

        return VStack(alignment: .leading, spacing: 18) {
            Text(report.course.longName ?? report.course.shortName ?? report.course.courseID)
                .font(.system(size: 28, weight: .bold, design: .rounded))
            Text(report.school?.name ?? report.course.courseID)
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                CapsuleTag(text: "Course \(report.course.courseID)")
                CapsuleTag(text: report.course.status?.capitalized ?? "Unknown Status")
                if appState.selectedItem.map(appState.itemHasDeletedState) == true {
                    CapsuleTag(text: "Has Deleted Enrollments")
                }
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 10)], spacing: 10) {
                StatCard(title: "Sections", value: "\(report.sections.count)")
                StatCard(title: "Active Sections", value: "\(report.activeSections)")
                StatCard(title: "Enrollments", value: "\(report.totalEnrollments)")
                StatCard(title: "Student Enrollments", value: "\(report.studentEnrollments)")
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Roster View")
                    .font(.title3.weight(.semibold))

                Picker("Term", selection: $appState.selectedCourseTermID) {
                    Text("All Terms").tag("all")
                    ForEach(report.availableTerms, id: \.termID) { term in
                        Text(term.name ?? term.termID).tag(term.termID)
                    }
                }
                .pickerStyle(.segmented)

                if filteredRosters.isEmpty {
                    Text("No sections matched the selected term.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(filteredRosters, id: \.section.sectionID) { roster in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(roster.section.name ?? roster.section.sectionID)
                                .font(.headline)
                            Text([roster.school?.name, roster.terms.compactMap(\.name).joined(separator: ", ")]
                                .compactMap { value in
                                    guard let value, !value.isEmpty else { return nil }
                                    return value
                                }
                                .joined(separator: " • "))
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            if !roster.teachers.isEmpty {
                                summaryTextRow(
                                    title: "Teachers",
                                    value: roster.teachers.map(\.displayNameForUI).joined(separator: ", ")
                                )
                            }

                            summaryTextRow(
                                title: "Students",
                                value: roster.students.isEmpty ? "No students found" : roster.students.map(\.displayNameForUI).joined(separator: ", ")
                            )
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
            }
        }
    }

    private func summaryList(title: String, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.title3.weight(.semibold))
            ForEach(items, id: \.self) { item in
                Text(item)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private func summaryTextRow(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout)
        }
    }

    private func filteredCourseRosters(for report: CourseDetailReport) -> [CourseSectionRoster] {
        if appState.selectedCourseTermID == "all" {
            return report.rosters
        }

        return report.rosters.filter { roster in
            roster.terms.contains(where: { $0.termID == appState.selectedCourseTermID })
        }
    }

    private func enrollmentLooksDeleted(_ enrollment: NormalizedEnrollment) -> Bool {
        let normalizedStatus = (enrollment.status ?? "").lowercased()
        let originalStatus = enrollment.original?.fields["status"]?.stringValue?.lowercased() ?? ""
        return normalizedStatus.contains("delete") || originalStatus.contains("delete")
    }

    private func deletionMessage(for enrollment: NormalizedEnrollment) -> String {
        let originalStatus = enrollment.original?.fields["status"]?.stringValue
        if let originalStatus, !originalStatus.isEmpty, originalStatus.lowercased() != (enrollment.status ?? "").lowercased() {
            return "This enrollment was marked for removal. Current status: \(enrollment.status ?? "unknown"), original feed status: \(originalStatus)."
        }
        return "This enrollment was removed or marked for deletion in the source data."
    }

    private func filteredUserEnrollments(for report: CollatedUserReport) -> [CollatedEnrollment] {
        switch appState.selectedScheduleStatusFilter {
        case .all:
            return report.enrollments
        case .current:
            return report.enrollments.filter { scheduleStatus(for: $0.enrollment) == .current }
        case .deleted:
            return report.enrollments.filter { scheduleStatus(for: $0.enrollment) == .deleted }
        }
    }

    private func scheduleStatus(for enrollment: NormalizedEnrollment) -> ScheduleStatusFilter {
        let normalizedStatus = (enrollment.status ?? "").lowercased()

        if normalizedStatus == "deleted" || normalizedStatus.contains("deleted") {
            return .deleted
        }
        return .current
    }

    private var consolePane: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Output")
                .font(.headline)
            ScrollView {
                Text(appState.output.text.isEmpty ? "Activity will appear here." : appState.output.text)
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(10)
            }
            .frame(minHeight: 120, maxHeight: 180)
            .background(Color.black.opacity(0.92), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .foregroundStyle(.green)
        }
    }
}

private struct StatCard: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 22, weight: .semibold, design: .rounded))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct CompactStatCard: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
        }
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .padding(9)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct CapsuleTag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.thinMaterial, in: Capsule())
    }
}

private struct CanvasJSONAboutView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("About Canvas JSON Explorer")
                .font(.system(size: 28, weight: .bold, design: .rounded))

            VStack(alignment: .leading, spacing: 10) {
                AboutInfoRow(label: "Version", value: "1.0.2")
                AboutInfoRow(label: "Developer", value: "miketrcs")
                AboutInfoRow(label: "Project", value: "RCSOneRosterJSONParser")
                AboutInfoRow(label: "Purpose", value: "Inspect large Canvas/OneRoster-style JSON exports with local search, collated detail views, and schedule/roster review.")
            }

            Text("Built for fast local exploration of roster-style JSON data, including students, teachers, sections, courses, and deleted enrollment review.")
                .foregroundStyle(.secondary)

            HStack {
                Spacer()
                Button("Close") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(minWidth: 520, minHeight: 320, alignment: .topLeading)
    }
}

private struct CanvasJSONHelpView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Canvas JSON Explorer Help")
                    .font(.system(size: 28, weight: .bold, design: .rounded))

                HelpSection(
                    title: "Getting Started",
                    lines: [
                        "Click `Open JSON` and choose a normalized Canvas/OneRoster JSON export.",
                        "Use the `Students`, `Teachers`, `Sections`, and `Courses` tabs to move between search scopes.",
                        "Click a result to load the full detail view on the right."
                    ]
                )

                HelpSection(
                    title: "Search And Filters",
                    lines: [
                        "The top search box filters the active scope only.",
                        "The browse filter `All / Current / Deleted` is mainly for broad browsing and hides itself once you are actively searching or have selected a record.",
                        "Course search supports comma-separated terms such as teacher plus course or school plus course."
                    ]
                )

                HelpSection(
                    title: "Deleted Meaning",
                    lines: [
                        "In this dataset, deleted state is mostly driven by enrollments rather than top-level student, teacher, section, or course records.",
                        "For students and teachers, `Has Deleted Schedule Entries` means one or more linked enrollments are deleted.",
                        "For sections and courses, `Has Deleted Enrollments` means at least one linked enrollment is deleted."
                    ]
                )

                HelpSection(
                    title: "Detail Views",
                    lines: [
                        "Student and teacher records show a schedule filter on the right so you can switch between `All`, `Current`, and `Deleted` schedule entries.",
                        "Course details show linked sections, teachers, students, and term filtering.",
                        "The output pane shows the raw selected student JSON when available."
                    ]
                )

                HStack {
                    Spacer()
                    Button("Close") {
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(24)
        }
        .frame(minWidth: 640, minHeight: 520)
    }
}

private struct AboutInfoRow: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.body)
        }
    }
}

private struct HelpSection: View {
    let title: String
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.title3.weight(.semibold))
            ForEach(lines, id: \.self) { line in
                Text("• \(line)")
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private extension NormalizedUser {
    var displayNameForUI: String {
        let combined = [firstName, lastName].compactMap { $0 }.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return combined.isEmpty ? (loginID ?? email ?? userID) : combined
    }
}
