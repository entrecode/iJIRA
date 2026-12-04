#if DEBUG
import Foundation

/// Die erfundene Jira-Site des Demo-Modus: ein kleines Produktteam, das an der
/// App „Nova“ arbeitet, dazu eine Website und ein Service-Desk. Alle Zeiten
/// sind relativ zum Start der App, damit Screenshots immer frisch aussehen.
///
/// Thread-sicher über einen Lock — `DemoURLProtocol` ruft von beliebigen
/// Threads aus an. Schreibende Anfragen (Kommentar, Statuswechsel, Zuweisung)
/// ändern den Stand im Speicher, die Demo bleibt also bedienbar.
final class DemoWorld: @unchecked Sendable {
    static let shared = DemoWorld()

    let base = "https://\(DemoMode.siteHost)"
    let meId = "demo-sam"

    private let lock = NSLock()
    private let now = Date()
    private var users: [DemoUser] = []
    private var issues: [String: DemoIssue] = [:]
    private var nextCommentId = 30000
    private var nextIssueNumber = 161

    static let harvestUserId = 4242
    static let harvestProjectId = 501
    static let harvestTaskId = 601
    /// In der Demo gebuchte Harvest-Zeit; die übrigen Einträge entstehen aus
    /// den Jira-Worklogs.
    private var harvestLogged: [[String: Any]] = []

    private init() {
        users = Self.makeUsers()
        for issue in makeIssues() { issues[issue.key] = issue }
    }

    // MARK: - Stammdaten

    struct DemoUser {
        let id: String
        let name: String
        let colors: (UInt32, UInt32)
        var accountType = "atlassian"
        var initials: String {
            name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
        }
    }

    struct Status {
        let id: String
        let name: String
        let category: String
    }

    struct IssueType {
        let id: String
        let name: String
        let level: Int
    }

    static let todo = Status(id: "10000", name: "To Do", category: "new")
    static let inProgress = Status(id: "10001", name: "In Progress", category: "indeterminate")
    static let inReview = Status(id: "10002", name: "In Review", category: "indeterminate")
    static let done = Status(id: "10003", name: "Done", category: "done")
    static let waitingSupport = Status(id: "10010", name: "Waiting for support", category: "new")
    static let waitingCustomer = Status(id: "10011", name: "Waiting for customer", category: "indeterminate")
    static let resolved = Status(id: "10012", name: "Resolved", category: "done")
    static let softwareStatuses = [todo, inProgress, inReview, done]
    static let serviceStatuses = [waitingSupport, waitingCustomer, resolved]

    static let epic = IssueType(id: "10100", name: "Epic", level: 1)
    static let story = IssueType(id: "10101", name: "Story", level: 0)
    static let bug = IssueType(id: "10102", name: "Bug", level: 0)
    static let task = IssueType(id: "10103", name: "Task", level: 0)
    static let subtask = IssueType(id: "10104", name: "Sub-task", level: -1)
    static let serviceRequest = IssueType(id: "10105", name: "Service request", level: 0)

    struct Project {
        let id: String
        let key: String
        let name: String
        let type: String
        let issueTypes: [IssueType]
        let components: [String]
    }

    static let projects = [
        Project(id: "10000", key: "NOVA", name: "Nova App", type: "software",
                issueTypes: [story, bug, task, epic, subtask],
                components: ["Sync", "Checkout", "Notifications", "Onboarding"]),
        Project(id: "10001", key: "WEB", name: "Website", type: "software",
                issueTypes: [task, bug, story], components: ["Pricing", "Blog"]),
        Project(id: "10002", key: "HELP", name: "Help Center", type: "service_desk",
                issueTypes: [serviceRequest], components: []),
    ]

    struct Board {
        let id: Int
        let name: String
        let type: String
        let projectKey: String
    }

    static let boards = [
        Board(id: 1, name: "Nova App", type: "scrum", projectKey: "NOVA"),
        Board(id: 2, name: "Website", type: "kanban", projectKey: "WEB"),
    ]

    static let teams = [("team-mobile", "Mobile"), ("team-web", "Web"), ("team-payments", "Payments")]
    static let labels = ["android", "design", "ios", "offline", "payments", "tech-debt"]
    static let versions = [("10200", "4.11", true), ("10201", "4.12", false), ("10202", "4.13", false)]

    private static func makeUsers() -> [DemoUser] {
        [
            DemoUser(id: "demo-sam", name: "Sam Rivera", colors: (0x2E8CFF, 0x5A6CFF)),
            DemoUser(id: "demo-anna", name: "Anna Kowalski", colors: (0xFF5C8A, 0xFF9F43)),
            DemoUser(id: "demo-jonas", name: "Jonas Weber", colors: (0x00C2A8, 0x00E5FF)),
            DemoUser(id: "demo-priya", name: "Priya Nair", colors: (0xA66CFF, 0xFF5CC8)),
            DemoUser(id: "demo-lucas", name: "Lucas Martin", colors: (0xFFB020, 0xFF6B3D)),
            DemoUser(id: "demo-mei", name: "Mei Tanaka", colors: (0x00E5FF, 0x2E8CFF)),
            DemoUser(id: "demo-omar", name: "Omar Haddad", colors: (0x4CD964, 0x00C2A8)),
            DemoUser(id: "demo-lena", name: "Lena Fischer", colors: (0x8E8E93, 0x5A6CFF), accountType: "customer"),
        ]
    }

    // MARK: - Zeit

    private func minutesAgo(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }

    /// Kalendertag relativ zu heute, zur gegebenen Uhrzeit.
    private func day(_ offset: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        let calendar = AppTime.calendar
        let start = calendar.startOfDay(for: now)
        let day = calendar.date(byAdding: .day, value: offset, to: start) ?? start
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }

    private var sprintStart: Date { day(-8, 9) }
    private var sprintEnd: Date { day(6, 17) }

    // MARK: - Issues

    final class DemoIssue {
        let id: String
        let key: String
        var summary: String
        let type: IssueType
        var status: Status
        var priority: String
        var assignee: String?
        let reporter: String
        let parent: String?
        var sprint: Int?
        var updated: Date
        var description: [String: Any]?
        var testPlan: [String: Any]?
        var labels: [String] = []
        var components: [String] = []
        var fixVersion: String?
        var team: String?
        var comments: [Comment] = []
        var history: [Change] = []
        var worklogs: [(Date, Int)] = []
        var links: [(type: String, partnerIsOutward: Bool, key: String)] = []
        var attachments: [Attachment] = []

        var projectKey: String { String(key.split(separator: "-").first ?? "") }

        init(_ key: String, _ type: IssueType, _ summary: String, status: Status,
             priority: String = "Medium", assignee: String? = "demo-sam",
             reporter: String = "demo-priya", parent: String? = nil, sprint: Int? = nil,
             updated: Date) {
            self.id = String(10000 + (Int(key.split(separator: "-").last ?? "0") ?? 0))
                + (key.hasPrefix("NOVA") ? "" : key.hasPrefix("WEB") ? "1" : "2")
            self.key = key
            self.type = type
            self.summary = summary
            self.status = status
            self.priority = priority
            self.assignee = assignee
            self.reporter = reporter
            self.parent = parent
            self.sprint = sprint
            self.updated = updated
        }
    }

    struct Comment {
        let id: String
        let author: String
        let created: Date
        let body: [String: Any]
        var jsdPublic: Bool? = nil
    }

    struct Change {
        let id: String
        let author: String
        let created: Date
        let field: String
        let from: String?
        let to: String?
    }

    struct Attachment {
        let id: String
        let filename: String
        let created: Date
        let author: String
    }

    private func makeIssues() -> [DemoIssue] {
        var list: [DemoIssue] = []
        func add(_ issue: DemoIssue) -> DemoIssue { list.append(issue); return issue }
        let hour = 3600

        // Epics
        _ = add(DemoIssue("NOVA-100", Self.epic, "Offline mode", status: Self.inProgress, assignee: "demo-priya", updated: day(-3, 10)))
        _ = add(DemoIssue("NOVA-110", Self.epic, "Checkout redesign", status: Self.inProgress, assignee: "demo-priya", updated: day(-4, 15)))
        _ = add(DemoIssue("NOVA-120", Self.epic, "Push notifications", status: Self.todo, assignee: "demo-priya", updated: day(-6, 11)))

        // Laufender Sprint (24)
        let sync = add(DemoIssue("NOVA-142", Self.story, "Resolve sync conflicts after editing offline",
                                 status: Self.inProgress, priority: "High", parent: "NOVA-100", sprint: 24,
                                 updated: minutesAgo(3)))
        sync.labels = ["ios", "offline"]
        sync.components = ["Sync"]
        sync.fixVersion = "4.12"
        sync.team = "team-mobile"
        sync.worklogs = [(day(-7, 10), 2 * hour), (day(-6, 14), 3 * hour / 2), (day(-2, 9), 3 * hour)]
        sync.description = ADF.doc([
            ADF.p([ADF.t("When two devices edit the same note while offline, the device that syncs last overwrites the other one. Edits should merge, and we only ask when both sides changed the same field.")]),
            ADF.heading(3, "Acceptance criteria"),
            ADF.tasks([
                (true, [ADF.t("Edits to different fields merge without asking")]),
                (false, [ADF.t("Same field on both devices: show the conflict screen")]),
                (false, [ADF.t("Every merge shows up in the sync log")]),
            ]),
            ADF.panel("info", [ADF.p([ADF.t("Prototype build "), ADF.t("4.12 (231)", ["strong"]), ADF.t(" is on TestFlight for the team.")])]),
            ADF.p([ADF.t("Design: "), ADF.mention(user("demo-anna")), ADF.t(" · QA: "), ADF.mention(user("demo-lucas"))]),
        ])
        sync.testPlan = ADF.doc([
            ADF.ordered([
                [ADF.t("Turn on airplane mode on an iPhone and an iPad")],
                [ADF.t("Change the title on one device and the checklist on the other")],
                [ADF.t("Turn airplane mode off on both: both changes are there")],
                [ADF.t("Change the same title on both devices: the conflict screen appears")],
            ]),
        ])
        sync.links = [("Blocks", false, "NOVA-138"), ("Relates", true, "NOVA-156")]
        sync.attachments = [Attachment(id: "20001", filename: "conflict-screen.png", created: day(-1, 16, 12), author: "demo-anna")]
        sync.comments = [
            Comment(id: "30001", author: "demo-jonas", created: day(-2, 14, 20), body: ADF.doc([
                ADF.p([ADF.t("First version is up for review. Fields merge one by one now; only the same field on both sides counts as a conflict:")]),
                ADF.code("let merged = try SyncMerge.resolve(local, remote, strategy: .perField)", language: "swift"),
            ])),
            Comment(id: "30002", author: "demo-sam", created: day(-2, 15, 5), body: ADF.doc([
                ADF.p([ADF.t("Nice! What happens to checklist items that were reordered on one device and edited on the other?")]),
            ])),
            Comment(id: "30003", author: "demo-anna", created: minutesAgo(25), body: ADF.doc([
                ADF.p([ADF.mention(user("demo-sam")), ADF.t(" the conflict screen is in the prototype now. I kept the buttons short: "),
                       ADF.t("Keep both", ["strong"]), ADF.t(" and "), ADF.t("Use this version", ["strong"]), ADF.t(".")]),
            ])),
            Comment(id: "30004", author: "demo-jonas", created: minutesAgo(3), body: ADF.doc([
                ADF.p([ADF.mention(user("demo-sam")), ADF.t(" reordering is handled in "), ADF.card(base, "NOVA-143"),
                       ADF.t(". Merged into "), ADF.t("release/4.12", ["code"]), ADF.t(", can you give it a spin before the review?")]),
            ])),
        ]
        sync.history = [Change(id: "40001", author: "demo-sam", created: day(-7, 9, 40), field: "status", from: "To Do", to: "In Progress")]

        _ = add(DemoIssue("NOVA-143", Self.subtask, "Keep checklist order when merging", status: Self.done,
                          assignee: "demo-jonas", parent: "NOVA-142", sprint: 24, updated: day(-1, 17)))
        let log = add(DemoIssue("NOVA-144", Self.subtask, "Write merged edits to the sync log", status: Self.inProgress,
                                parent: "NOVA-142", sprint: 24, updated: day(-1, 11)))
        log.worklogs = [(day(-1, 10), hour)]

        let cart = add(DemoIssue("NOVA-145", Self.bug, "Cart total ignores discount codes after an app restart",
                                 status: Self.inReview, priority: "High", reporter: "demo-lucas",
                                 parent: "NOVA-110", sprint: 24, updated: minutesAgo(9)))
        cart.components = ["Checkout"]
        cart.labels = ["payments"]
        cart.fixVersion = "4.12"
        cart.worklogs = [(day(-3, 13), 2 * hour), (day(-1, 15), hour)]
        cart.description = ADF.doc([ADF.p([ADF.t("After a restart the cart shows the full price, although the discount code is still listed.")])])
        cart.comments = [
            Comment(id: "30010", author: "demo-lucas", created: minutesAgo(40), body: ADF.doc([
                ADF.p([ADF.t("Repro on 4.11.2, iPhone 13, iOS 18.1:")]),
                ADF.ordered([
                    [ADF.t("Add a discount code in the cart")],
                    [ADF.t("Force-quit the app")],
                    [ADF.t("Open the cart again: the total is back to the full price")],
                ]),
            ])),
            Comment(id: "30011", author: "demo-sam", created: minutesAgo(14), body: ADF.doc([
                ADF.p([ADF.t("Found it: the cart was restored from the cache before the codes were loaded. Fix is in review.")]),
            ])),
            Comment(id: "30012", author: "demo-lucas", created: minutesAgo(9), body: ADF.doc([
                ADF.p([ADF.t("Confirmed on "), ADF.t("4.12 (231)", ["code"]), ADF.t(": the discount survives a restart now. I'll close it after the review.")]),
            ])),
        ]
        cart.history = [Change(id: "40010", author: "demo-sam", created: minutesAgo(12), field: "status", from: "In Progress", to: "In Review")]

        let queue = add(DemoIssue("NOVA-138", Self.story, "Queue changes while offline and retry with backoff",
                                  status: Self.done, reporter: "demo-priya", parent: "NOVA-100", sprint: 24,
                                  updated: minutesAgo(50)))
        queue.worklogs = [(day(-8, 11), 3 * hour), (day(-7, 14), 4 * hour), (day(-5, 10), 2 * hour)]
        queue.comments = [
            Comment(id: "30020", author: "demo-lucas", created: minutesAgo(51), body: ADF.doc([
                ADF.p([ADF.t("Tested on the subway between two stations: the queue survives airplane mode and app restarts. Closing.")]),
            ])),
        ]
        queue.history = [Change(id: "40020", author: "demo-lucas", created: minutesAgo(50), field: "status", from: "In Review", to: "Done")]

        let pay = add(DemoIssue("NOVA-149", Self.story, "Apple Pay in the new checkout", status: Self.inProgress,
                                parent: "NOVA-110", sprint: 24, updated: minutesAgo(70)))
        pay.components = ["Checkout"]
        pay.team = "team-payments"
        pay.worklogs = [(day(-4, 9), 2 * hour), (day(-3, 16), 2 * hour)]
        pay.comments = [
            Comment(id: "30030", author: "demo-priya", created: minutesAgo(71), body: ADF.doc([
                ADF.p([ADF.t("Apple Pay is the most requested payment method in the last survey. Could you take this one for 4.12?")]),
            ])),
        ]
        pay.history = [Change(id: "40030", author: "demo-priya", created: minutesAgo(70), field: "assignee", from: nil, to: "Sam Rivera")]

        let start = add(DemoIssue("NOVA-147", Self.task, "Measure cold start on older iPhones", status: Self.todo,
                                  priority: "Low", parent: "NOVA-100", sprint: 24, updated: day(-5, 10)))
        start.components = ["Onboarding"]
        _ = add(DemoIssue("NOVA-151", Self.bug, "Badge count stays at 1 after reading all messages", status: Self.todo,
                          reporter: "demo-mei", parent: "NOVA-120", sprint: 24, updated: day(-3, 12)))
        let banner = add(DemoIssue("NOVA-133", Self.story, "Show an offline banner with the last sync time", status: Self.done,
                                   priority: "Low", parent: "NOVA-100", sprint: 24, updated: day(-4, 16)))
        banner.worklogs = [(day(-6, 10), 5 * hour / 2)]
        let sdk = add(DemoIssue("NOVA-140", Self.task, "Update the payment SDK to 24.2", status: Self.done,
                                parent: "NOVA-110", sprint: 24, updated: day(-5, 15)))
        sdk.worklogs = [(day(-6, 15), 3 * hour / 2)]

        // Nächster Sprint (25)
        _ = add(DemoIssue("NOVA-152", Self.story, "Rich push notifications with images", status: Self.todo,
                          parent: "NOVA-120", sprint: 25, updated: day(-2, 11)))
        _ = add(DemoIssue("NOVA-155", Self.story, "Saved payment methods", status: Self.todo,
                          parent: "NOVA-110", sprint: 25, updated: day(-2, 12)))
        _ = add(DemoIssue("NOVA-156", Self.story, "Conflict screen: compare both versions", status: Self.todo,
                          priority: "High", parent: "NOVA-100", sprint: 25, updated: day(-1, 9)))

        // Ohne Sprint
        _ = add(DemoIssue("NOVA-158", Self.bug, "Crash in SyncWorker on iOS 17.5", status: Self.todo,
                          priority: "High", reporter: "demo-omar", updated: day(-1, 18)))
        _ = add(DemoIssue("NOVA-160", Self.task, "Dark mode for receipts", status: Self.todo,
                          priority: "Low", reporter: "demo-anna", updated: day(-6, 14)))

        // Website (Kanban)
        let pricing = add(DemoIssue("WEB-44", Self.story, "Pricing page: monthly / annual toggle", status: Self.inProgress,
                                    reporter: "demo-mei", updated: day(-1, 11)))
        pricing.components = ["Pricing"]
        pricing.comments = [
            Comment(id: "30040", author: "demo-mei", created: day(-1, 11), body: ADF.doc([
                ADF.p([ADF.t("The toggle looks great on desktop. On small screens the savings label wraps, I'd move it below the price.")]),
            ])),
        ]
        _ = add(DemoIssue("WEB-41", Self.task, "Spanish copy for the cookie banner", status: Self.todo,
                          priority: "Low", reporter: "demo-mei", updated: day(-4, 9)))
        _ = add(DemoIssue("WEB-39", Self.story, "Author pages for the blog", status: Self.done,
                          reporter: "demo-mei", updated: day(-2, 16)))

        // Service-Desk
        let help = add(DemoIssue("HELP-88", Self.serviceRequest, "Can't sign in after resetting my password",
                                 status: Self.waitingSupport, reporter: "demo-lena", updated: minutesAgo(34)))
        help.comments = [
            Comment(id: "30050", author: "demo-lena", created: day(-1, 16, 40), body: ADF.doc([
                ADF.p([ADF.t("Hi, since I reset my password yesterday the app keeps saying “Invalid credentials”. The website works fine.")]),
            ]), jsdPublic: true),
            Comment(id: "30051", author: "demo-omar", created: day(-1, 17, 5), body: ADF.doc([
                ADF.p([ADF.t("Probably the token cache again, see "), ADF.card(base, "NOVA-158"), ADF.t(". "),
                       ADF.mention(user("demo-sam")), ADF.t(" could you check the logs for her account?")]),
            ]), jsdPublic: false),
            Comment(id: "30052", author: "demo-lena", created: minutesAgo(34), body: ADF.doc([
                ADF.p([ADF.t("Still the same this morning. I'm using the app on an iPad, in case that matters.")]),
            ]), jsdPublic: true),
        ]
        return list
    }

    private func user(_ id: String) -> DemoUser {
        users.first { $0.id == id } ?? users[0]
    }

    // MARK: - JSON

    private func userJSON(_ id: String?) -> Any {
        guard let id else { return NSNull() }
        let u = user(id)
        // Als data:-URL: AsyncImage lädt an URLProtocol vorbei, eine
        // http-Adresse ginge also ins Netz.
        let avatar = avatarDataURL(u)
        return [
            "accountId": u.id,
            "displayName": u.name,
            "emailAddress": u.name.lowercased().replacingOccurrences(of: " ", with: ".") + "@example.com",
            "avatarUrls": ["16x16": avatar, "24x24": avatar, "32x32": avatar, "48x48": avatar],
            "accountType": u.accountType,
            "active": true,
        ] as [String: Any]
    }

    private var avatarCache: [String: String] = [:]

    private func avatarDataURL(_ u: DemoUser) -> String {
        if let cached = avatarCache[u.id] { return cached }
        let url = "data:image/png;base64," + DemoImages.avatar(initials: u.initials, colors: u.colors).base64EncodedString()
        avatarCache[u.id] = url
        return url
    }

    private func statusJSON(_ s: Status) -> [String: Any] {
        ["id": s.id, "name": s.name, "statusCategory": ["key": s.category]]
    }

    private func typeJSON(_ t: IssueType) -> [String: Any] {
        ["id": t.id, "name": t.name, "hierarchyLevel": t.level, "subtask": t.level < 0]
    }

    private func priorityJSON(_ name: String) -> [String: Any] {
        let ids = ["Highest": "1", "High": "2", "Medium": "3", "Low": "4", "Lowest": "5"]
        return ["id": ids[name] ?? "3", "name": name,
                "iconUrl": "\(base)/images/icons/priorities/\(name.lowercased()).svg"]
    }

    private func parentJSON(_ key: String?) -> Any {
        guard let key, let p = issues[key] else { return NSNull() }
        return ["key": p.key, "id": p.id,
                "fields": ["summary": p.summary, "status": statusJSON(p.status), "issuetype": typeJSON(p.type)]] as [String: Any]
    }

    private func worklogJSON(_ issue: DemoIssue) -> [String: Any] {
        let entries = issue.worklogs.enumerated().map { index, entry in
            ["id": "\(issue.id)\(index)", "started": JiraDate.string(from: entry.0),
             "timeSpentSeconds": entry.1] as [String: Any]
        }
        return ["total": entries.count, "maxResults": 20, "worklogs": entries]
    }

    /// Für Suche und Agile-Endpoints: alle Felder, die irgendein Aufrufer
    /// anfragt — überzählige ignorieren die DTOs.
    private func searchIssueJSON(_ issue: DemoIssue) -> [String: Any] {
        ["id": issue.id, "key": issue.key, "fields": [
            "summary": issue.summary,
            "updated": JiraDate.string(from: issue.updated),
            "status": statusJSON(issue.status),
            "priority": priorityJSON(issue.priority),
            "issuetype": typeJSON(issue.type),
            "assignee": userJSON(issue.assignee),
            "parent": parentJSON(issue.parent),
            "timespent": issue.worklogs.reduce(0) { $0 + $1.1 },
            "worklog": worklogJSON(issue),
        ] as [String: Any]]
    }

    private func sprintJSON(_ id: Int) -> [String: Any] {
        let active = id == 24
        let start: Date = active ? sprintStart : sprintEnd
        let end: Date = active ? sprintEnd : day(20, 17)
        return ["id": id, "name": "Nova Sprint \(id)", "state": active ? "active" : "future",
                "startDate": JiraDate.string(from: start), "endDate": JiraDate.string(from: end)]
    }

    private func detailJSON(_ issue: DemoIssue) -> [String: Any] {
        let project = Self.projects.first { $0.key == issue.projectKey }
        var fields: [String: Any] = [
            "summary": issue.summary,
            "description": issue.description ?? NSNull(),
            "status": statusJSON(issue.status),
            "assignee": userJSON(issue.assignee),
            "reporter": userJSON(issue.reporter),
            "parent": parentJSON(issue.parent),
            "issuetype": typeJSON(issue.type),
            "project": ["id": project?.id ?? "", "key": issue.projectKey, "name": project?.name ?? ""],
            "updated": JiraDate.string(from: issue.updated),
            "priority": priorityJSON(issue.priority),
            "components": issue.components.map { name in
                ["id": componentId(name), "name": name]
            },
            "labels": issue.labels,
            "fixVersions": issue.fixVersion.map { name in
                [["id": Self.versions.first { $0.1 == name }?.0 ?? "", "name": name]]
            } ?? [],
            "issuelinks": issue.links.enumerated().compactMap { index, link -> [String: Any]? in
                guard let partner = issues[link.key] else { return nil }
                let type: [String: Any] = link.type == "Blocks"
                    ? ["id": "10000", "name": "Blocks", "inward": "is blocked by", "outward": "blocks"]
                    : ["id": "10003", "name": "Relates", "inward": "relates to", "outward": "relates to"]
                let partnerJSON: [String: Any] = ["key": partner.key, "id": partner.id, "fields": [
                    "summary": partner.summary, "status": statusJSON(partner.status), "issuetype": typeJSON(partner.type)]]
                return ["id": "\(issue.id)\(index)", "type": type,
                        link.partnerIsOutward ? "outwardIssue" : "inwardIssue": partnerJSON]
            },
            "attachment": issue.attachments.map { a in
                ["id": a.id, "filename": a.filename, "mimeType": "image/png",
                 "content": "\(base)/rest/api/3/attachment/content/\(a.id)",
                 "thumbnail": "\(base)/rest/api/3/attachment/thumbnail/\(a.id)",
                 "size": 182_000, "created": JiraDate.string(from: a.created), "author": userJSON(a.author)] as [String: Any]
            },
        ]
        if let testPlan = issue.testPlan { fields["customfield_10050"] = testPlan }
        if let team = issue.team, let name = Self.teams.first(where: { $0.0 == team })?.1 {
            fields["customfield_10001"] = ["id": team, "name": name, "title": name]
        }
        if let sprint = issue.sprint { fields["customfield_10020"] = [sprintJSON(sprint)] }
        return ["id": issue.id, "key": issue.key, "fields": fields]
    }

    private func componentId(_ name: String) -> String {
        let all = Self.projects.flatMap(\.components)
        return String(10300 + (all.firstIndex(of: name) ?? 0))
    }

    private func commentJSON(_ c: Comment) -> [String: Any] {
        var json: [String: Any] = [
            "id": c.id, "author": userJSON(c.author), "body": c.body,
            "created": JiraDate.string(from: c.created), "updated": JiraDate.string(from: c.created),
        ]
        if let jsdPublic = c.jsdPublic { json["jsdPublic"] = jsdPublic }
        return json
    }

    // MARK: - Antworten

    struct Response {
        var status = 200
        var body = Data()
        var contentType = "application/json"

        static func json(_ object: Any, status: Int = 200) -> Response {
            Response(status: status, body: (try? JSONSerialization.data(withJSONObject: object)) ?? Data())
        }
        static let noContent = Response(status: 204)
        static let notFound = json(["errorMessages": ["Not found in the demo site."]], status: 404)
    }

    func respond(method: String, url: URL, body: Data?) -> Response {
        lock.lock()
        defer { lock.unlock() }
        let parts = url.path.split(separator: "/").map(String.init)
        let query = Dictionary(
            (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") },
            uniquingKeysWith: { first, _ in first })
        let json = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        if url.host == DemoMode.harvestHost {
            return harvest(method, Array(parts.dropFirst()), json)  // ohne "v2"
        }

        switch parts.first {
        case "demo":
            if parts.count == 3, parts[1] == "avatar" {
                let id = parts[2].replacingOccurrences(of: ".png", with: "")
                let u = user(id)
                return Response(body: DemoImages.avatar(initials: u.initials, colors: u.colors), contentType: "image/png")
            }
        case "_edge":
            return .json(["cloudId": "demo-cloud"])
        case "gateway":
            if (json["query"] as? String)?.contains("issueByKey") == true {
                return .json(["data": ["jira": ["issueByKey": ["id": "ari:demo", "isArchived": false]]]])
            }
            return .json(["data": ["unarchiveIssue": ["success": true]]])
        case "rest":
            if parts.count >= 3, parts[1] == "agile" { return agile(method, Array(parts.dropFirst(3)), query) }
            if parts.count >= 3, parts[1] == "api" { return api(method, Array(parts.dropFirst(3)), query, json) }
        default:
            break
        }
        return .notFound
    }

    // MARK: - Harvest

    /// Harvest-API v2: Sams Zeiteinträge spiegeln die Jira-Worklogs, so zeigen
    /// Zeit-Button und Review & Plan dieselben Stunden wie ohne Harvest.
    private func harvest(_ method: String, _ p: [String], _ json: [String: Any]) -> Response {
        switch (method, p.joined(separator: "/")) {
        case ("GET", "users/me"):
            return .json(["id": Self.harvestUserId, "first_name": "Sam", "last_name": "Rivera"])
        case ("GET", "users/me/project_assignments"):
            let tasks = [(Self.harvestTaskId, "Development"), (602, "Design"), (603, "Meetings")]
            return .json(["project_assignments": [[
                "id": 1, "project": ["id": Self.harvestProjectId, "name": "Nova App"], "client": ["name": "Nova Labs"],
                "task_assignments": tasks.map { ["id": $0.0 + 1000, "task": ["id": $0.0, "name": $0.1], "billable": true] },
            ] as [String: Any]], "next_page": NSNull()])
        case ("GET", "time_entries"):
            var entries: [[String: Any]] = []
            for issue in issues.values.sorted(by: { $0.key < $1.key }) {
                for (index, log) in issue.worklogs.enumerated() {
                    entries.append(["id": (Int(issue.id) ?? 0) * 10 + index, "hours": Double(log.1) / 3600,
                                    "spent_date": AppTime.isoDay(log.0), "notes": "\(issue.key): \(issue.summary)",
                                    "external_reference": ["id": issue.id, "permalink": "\(base)/browse/\(issue.key)"]])
                }
            }
            return .json(["time_entries": entries + harvestLogged, "next_page": NSNull()])
        case ("POST", "time_entries"):
            var entry = json
            entry["id"] = 900_000 + harvestLogged.count
            harvestLogged.append(entry)
            return .json(entry, status: 201)
        default:
            return .json(["message": "Not found in the demo."], status: 404)
        }
    }

    private func api(_ method: String, _ p: [String], _ query: [String: String], _ json: [String: Any]) -> Response {
        switch (method, p.first ?? "", p.count) {
        case ("GET", "myself", _):
            return .json(userJSON(meId))
        case ("POST", "search", _):
            return search(json)
        case ("GET", "issue", 2) where p[1] == "picker":
            let q = (query["query"] ?? "").lowercased()
            let hits = issues.values.filter { q.isEmpty || $0.key.lowercased().contains(q) || $0.summary.lowercased().contains(q) }
                .sorted { $0.updated > $1.updated }.prefix(8)
            return .json(["sections": [["label": "History", "issues": hits.map {
                ["id": Int($0.id) ?? 0, "key": $0.key, "summaryText": $0.summary] as [String: Any]
            }]]])
        case (_, "issue", _) where p.count >= 2 && p[1] == "createmeta":
            return createMeta(p)
        case ("POST", "issue", 1):
            return createIssue(json)
        case (_, "issue", _) where p.count >= 2:
            return issueRoute(method, p, query, json)
        case ("GET", "attachment", _):
            return Response(body: DemoImages.conflictScreen, contentType: "image/png")
        case ("HEAD", "attachment", _):
            return .notFound
        case ("GET", "project", 2) where p[1] == "search":
            return .json(["values": Self.projects.map {
                ["id": $0.id, "key": $0.key, "name": $0.name, "projectTypeKey": $0.type] as [String: Any]
            }, "isLast": true])
        case ("GET", "project", 2):
            let project = Self.projects.first { $0.key == p[1] }
            return .json(["id": project?.id ?? "", "key": p[1], "name": project?.name ?? "", "projectTypeKey": project?.type ?? "software"])
        case ("GET", "project", 3) where p[2] == "components":
            let project = Self.projects.first { $0.key == p[1] }
            return .json((project?.components ?? []).map { ["id": componentId($0), "name": $0] })
        case ("GET", "project", 3) where p[2] == "versions":
            return .json(p[1] == "NOVA" ? Self.versions.map { ["id": $0.0, "name": $0.1, "released": $0.2, "archived": false] as [String: Any] } : [])
        case ("GET", "users", _), ("GET", "user", _):
            // users/search, user/search und user/assignable/search: nur Team-Accounts.
            let q = (query["query"] ?? "").lowercased()
            return .json(users.filter { u in
                u.accountType == "atlassian" && (q.isEmpty || u.name.lowercased().contains(q))
            }.map { userJSON($0.id) })
        case ("GET", "label", _):
            return .json(["values": Self.labels, "isLast": true])
        case ("GET", "issueLinkType", _):
            return .json(["issueLinkTypes": [
                ["id": "10000", "name": "Blocks", "inward": "is blocked by", "outward": "blocks"],
                ["id": "10003", "name": "Relates", "inward": "relates to", "outward": "relates to"],
            ]])
        case ("GET", "field", _):
            return .json([
                ["id": "summary", "name": "Summary", "schema": ["type": "string"]],
                ["id": "customfield_10001", "name": "Team",
                 "schema": ["type": "team", "custom": "com.atlassian.teams:rm-teams-custom-field-team"]],
                ["id": "customfield_10020", "name": "Sprint",
                 "schema": ["type": "array", "custom": "com.pyxis.greenhopper.jira:gh-sprint"]],
                ["id": "customfield_10050", "name": "Test plan",
                 "schema": ["type": "string", "custom": "com.atlassian.jira.plugin.system.customfieldtypes:textarea"]],
            ])
        case ("GET", "status", _):
            return .json((Self.softwareStatuses + Self.serviceStatuses).map(statusJSON))
        case ("GET", "jql", _):
            let q = (query["fieldValue"] ?? "").lowercased()
            return .json(["results": Self.teams.filter { q.isEmpty || $0.1.lowercased().contains(q) }
                .map { ["value": $0.0, "displayName": $0.1] }])
        case ("POST", "issueLink", _), ("DELETE", "issueLink", _):
            return .noContent
        default:
            return .notFound
        }
    }

    private func issueRoute(_ method: String, _ p: [String], _ query: [String: String], _ json: [String: Any]) -> Response {
        guard let issue = issues[p[1]] else { return .notFound }
        let sub = p.count > 2 ? p[2] : ""
        switch (method, sub) {
        case ("GET", ""):
            return .json(detailJSON(issue))
        case ("PUT", ""):
            let fields = json["fields"] as? [String: Any] ?? [:]
            if let summary = fields["summary"] as? String { issue.summary = summary }
            if let description = fields["description"] as? [String: Any] { issue.description = description }
            if let labels = fields["labels"] as? [String] { issue.labels = labels }
            issue.updated = Date()
            return .noContent
        case ("GET", "comment"):
            let ascending = query["orderBy"] == "created"
            let sorted = issue.comments.sorted { ascending ? $0.created < $1.created : $0.created > $1.created }
            let startAt = Int(query["startAt"] ?? "0") ?? 0
            let max = Int(query["maxResults"] ?? "50") ?? 50
            let page = sorted.dropFirst(startAt).prefix(max)
            return .json(["comments": page.map(commentJSON), "total": sorted.count, "startAt": startAt, "maxResults": max])
        case ("POST", "comment"):
            nextCommentId += 1
            let internalNote = (json["properties"] as? [[String: Any]])?.isEmpty == false
            let comment = Comment(id: String(nextCommentId), author: meId, created: Date(),
                                  body: json["body"] as? [String: Any] ?? ADF.doc([]),
                                  jsdPublic: issue.projectKey == "HELP" ? !internalNote : nil)
            issue.comments.append(comment)
            issue.updated = Date()
            return .json(commentJSON(comment), status: 201)
        case ("GET", "changelog"):
            let values = issue.history.map { change in
                ["id": change.id, "author": userJSON(change.author), "created": JiraDate.string(from: change.created),
                 "items": [["field": change.field, "fromString": change.from as Any? ?? NSNull(),
                            "toString": change.to as Any? ?? NSNull()] as [String: Any]]] as [String: Any]
            }
            return .json(["values": values, "total": values.count, "startAt": 0])
        case ("GET", "transitions"):
            let statuses = issue.projectKey == "HELP" ? Self.serviceStatuses : Self.softwareStatuses
            return .json(["transitions": statuses.filter { $0.id != issue.status.id }.map { s in
                ["id": "t\(s.id)", "name": s.name, "hasScreen": false,
                 "to": ["id": s.id, "name": s.name, "statusCategory": ["key": s.category]]] as [String: Any]
            }])
        case ("POST", "transitions"):
            let target = ((json["transition"] as? [String: Any])?["id"] as? String)?.dropFirst() ?? ""
            if let status = (Self.softwareStatuses + Self.serviceStatuses).first(where: { $0.id == target }) {
                issue.status = status
                issue.updated = Date()
            }
            return .noContent
        case ("PUT", "assignee"):
            issue.assignee = json["accountId"] as? String
            issue.updated = Date()
            return .noContent
        case ("GET", "worklog"):
            return .json(worklogJSON(issue))
        case ("POST", "attachments"):
            return .json([])
        default:
            return .noContent
        }
    }

    private func createMeta(_ p: [String]) -> Response {
        // createmeta/{projekt}/issuetypes[/{typ}]
        guard p.count >= 4, let project = Self.projects.first(where: { $0.key == p[2] }) else { return .notFound }
        if p.count == 4 {
            return .json(["issueTypes": project.issueTypes.map { ["id": $0.id, "name": $0.name, "subtask": $0.level < 0] }])
        }
        var fields: [[String: Any]] = [
            ["fieldId": "summary", "name": "Summary", "required": true, "hasDefaultValue": false],
            ["fieldId": "issuetype", "name": "Issue Type", "required": true, "hasDefaultValue": false],
            ["fieldId": "project", "name": "Project", "required": true, "hasDefaultValue": false],
            ["fieldId": "description", "name": "Description", "required": false, "hasDefaultValue": false],
            ["fieldId": "reporter", "name": "Reporter", "required": true, "hasDefaultValue": true],
        ]
        if project.type == "software" {
            fields += [
                ["fieldId": "components", "name": "Components", "required": false, "hasDefaultValue": false],
                ["fieldId": "customfield_10001", "name": "Team", "required": false, "hasDefaultValue": false],
                ["fieldId": "labels", "name": "Labels", "required": false, "hasDefaultValue": false],
            ]
        }
        return .json(["fields": fields, "total": fields.count])
    }

    private func createIssue(_ json: [String: Any]) -> Response {
        let fields = json["fields"] as? [String: Any] ?? [:]
        let projectKey = (fields["project"] as? [String: Any])?["key"] as? String ?? "NOVA"
        let typeId = (fields["issuetype"] as? [String: Any])?["id"] as? String
        let type = Self.projects.flatMap(\.issueTypes).first { $0.id == typeId } ?? Self.task
        let key = "\(projectKey)-\(nextIssueNumber)"
        nextIssueNumber += 1
        let issue = DemoIssue(key, type, fields["summary"] as? String ?? "", status: Self.todo,
                              reporter: meId, updated: Date())
        issue.description = fields["description"] as? [String: Any]
        issues[key] = issue
        return .json(["id": issue.id, "key": key], status: 201)
    }

    // MARK: - Suche

    private func search(_ json: [String: Any]) -> Response {
        let jql = json["jql"] as? String ?? ""
        var result: [DemoIssue]
        let mine = issues.values.filter { $0.assignee == meId }
        let sevenDaysAgo = now.addingTimeInterval(-7 * 86400)

        if jql.contains("comment ~ currentUser()") {
            // Issues, die mich betreffen (Newsfeed-Sync).
            result = issues.values.filter { issue in
                issue.updated >= sevenDaysAgo
                    && (issue.assignee == meId || issue.reporter == meId || !issue.comments.isEmpty)
            }
        } else if let range = jql.range(of: #"sprint = (\d+)"#, options: .regularExpression) {
            let sprint = Int(jql[range].split(separator: " ").last ?? "") ?? 0
            result = mine.filter { $0.sprint == sprint }
        } else if jql.contains("futureSprints()") {
            result = mine.filter { $0.sprint == nil && $0.status.category != "done" && $0.type.level >= 0 }
        } else if jql.contains("openSprints()") {
            result = mine.filter { $0.sprint != 24 && $0.status.category != "done" && $0.type.level >= 0 }
        } else if jql.hasPrefix("key in (") {
            let keys = jql.split(whereSeparator: { "(),\" ".contains($0) }).map(String.init)
            result = keys.compactMap { issues[$0] }
        } else if jql.hasPrefix("parent = ") {
            let parent = jql.split(separator: "\"").dropFirst().first.map(String.init) ?? ""
            result = issues.values.filter { $0.parent == parent }
        } else if jql.hasPrefix("text ~ ") {
            let text = jql.split(separator: "\"").dropFirst().first.map { $0.replacingOccurrences(of: "*", with: "").lowercased() } ?? ""
            result = issues.values.filter { $0.summary.lowercased().contains(text) || $0.key.lowercased().contains(text) }
        } else {
            result = []
        }
        result.sort { $0.updated > $1.updated }
        return .json(["issues": result.map(searchIssueJSON), "isLast": true, "total": result.count])
    }

    // MARK: - Agile

    private func agile(_ method: String, _ p: [String], _ query: [String: String]) -> Response {
        if method != "GET" { return .noContent }
        switch (p.first ?? "", p.count) {
        case ("board", 1):
            return .json(["values": Self.boards.map { b in
                ["id": b.id, "name": b.name, "type": b.type,
                 "location": ["projectKey": b.projectKey,
                              "displayName": Self.projects.first { $0.key == b.projectKey }?.name ?? ""]] as [String: Any]
            }, "isLast": true])
        case ("board", 3) where p[2] == "configuration":
            return .json(["columnConfig": ["columns": Self.softwareStatuses.map { ["name": $0.name, "statuses": [["id": $0.id]]] }]])
        case ("board", 3) where p[2] == "sprint":
            guard p[1] == "1" else { return .json(["values": []]) }
            let states = (query["state"] ?? "active,future").split(separator: ",").map(String.init)
            var values: [[String: Any]] = []
            if states.contains("active") { values.append(sprintJSON(24)) }
            if states.contains("future") { values.append(sprintJSON(25)) }
            return .json(["values": values])
        case ("board", 3) where p[2] == "issue":
            let board = Self.boards.first { String($0.id) == p[1] }
            let recent = now.addingTimeInterval(-7 * 86400)
            let result = issues.values.filter { issue in
                issue.assignee == meId && issue.projectKey == board?.projectKey
                    && (issue.status.category != "done" || issue.updated >= recent)
            }.sorted { $0.key < $1.key }
            return .json(["issues": result.map(searchIssueJSON), "total": result.count])
        case ("sprint", 3) where p[2] == "issue":
            let sprint = Int(p[1]) ?? 0
            let result = issues.values.filter { $0.assignee == meId && $0.sprint == sprint }.sorted { $0.key < $1.key }
            return .json(["issues": result.map(searchIssueJSON), "total": result.count])
        default:
            return .notFound
        }
    }
}

// MARK: - ADF-Bausteine

enum ADF {
    static func doc(_ content: [[String: Any]]) -> [String: Any] {
        ["type": "doc", "version": 1, "content": content]
    }

    static func p(_ inline: [[String: Any]]) -> [String: Any] {
        ["type": "paragraph", "content": inline]
    }

    static func t(_ text: String, _ marks: [String] = []) -> [String: Any] {
        var node: [String: Any] = ["type": "text", "text": text]
        if !marks.isEmpty { node["marks"] = marks.map { ["type": $0] } }
        return node
    }

    static func heading(_ level: Int, _ text: String) -> [String: Any] {
        ["type": "heading", "attrs": ["level": level], "content": [t(text)]]
    }

    static func mention(_ user: DemoWorld.DemoUser) -> [String: Any] {
        ["type": "mention", "attrs": ["id": user.id, "text": "@" + user.name]]
    }

    static func card(_ base: String, _ key: String) -> [String: Any] {
        ["type": "inlineCard", "attrs": ["url": "\(base)/browse/\(key)"]]
    }

    static func code(_ text: String, language: String) -> [String: Any] {
        ["type": "codeBlock", "attrs": ["language": language], "content": [t(text)]]
    }

    static func panel(_ type: String, _ content: [[String: Any]]) -> [String: Any] {
        ["type": "panel", "attrs": ["panelType": type], "content": content]
    }

    static func ordered(_ items: [[[String: Any]]]) -> [String: Any] {
        ["type": "orderedList", "attrs": ["order": 1],
         "content": items.map { ["type": "listItem", "content": [p($0)]] }]
    }

    static func tasks(_ items: [(Bool, [[String: Any]])]) -> [String: Any] {
        ["type": "taskList", "attrs": ["localId": UUID().uuidString],
         "content": items.map { done, inline in
             ["type": "taskItem", "attrs": ["localId": UUID().uuidString, "state": done ? "DONE" : "TODO"],
              "content": inline] as [String: Any]
         }]
    }
}
#endif
