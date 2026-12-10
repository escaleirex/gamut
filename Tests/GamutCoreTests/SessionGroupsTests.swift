import Foundation
import Testing

@testable import GamutCore

private func session(_ id: String, _ kind: AgentSession.Kind, _ activity: AgentActivity)
    -> AgentSession
{
    AgentSession(
        id: id, kind: kind, cwd: nil, activity: activity, startedAt: .distantPast,
        updatedAt: .distantPast)
}

@Test func groupsSessionsIntoCodeChatsAndAFK() {
    let groups = SessionGroups([
        session("waiting", .code, .waitingForUser),
        session("chat-idle", .chat, .idle),
        session("chat-turn", .chat, .waitingForUser),
        session("busy", .code, .usingTool("Bash")),
        session("asleep", .code, .idle),
        session("chat-busy", .chat, .responding),
    ])

    #expect(groups.code.map(\.id) == ["waiting", "busy"])
    #expect(groups.chats.map(\.id) == ["chat-turn", "chat-busy"])
    #expect(groups.afk.map(\.id) == ["chat-idle", "asleep"])
    #expect(!groups.isEmpty)
    #expect(SessionGroups([]).isEmpty)
}

private func t3(_ id: String, project: String?, age: TimeInterval, _ activity: AgentActivity)
    -> AgentSession
{
    var session = AgentSession(
        id: id, cwd: nil, provider: .t3, activity: activity,
        startedAt: Date(timeIntervalSince1970: 1000 - age),
        updatedAt: Date(timeIntervalSince1970: 1000 - age))
    session.project = project
    return session
}

@Test func t3SessionsGroupByProjectWithTheLatestFirst() {
    let groups = SessionGroups([
        t3("old", project: "Hopper", age: 500, .idle),
        t3("busy", project: "Anturio", age: 5, .thinking),
        t3("new", project: "Hopper", age: 50, .idle),
        t3("loose", project: nil, age: 900, .idle),
        session("claude", .code, .thinking),
    ])

    #expect(groups.t3Projects.map(\.name) == ["Anturio", "Hopper", "No project"])
    #expect(groups.t3Projects[1].sessions.map(\.id) == ["new", "old"])
    // They get project groups, not a provider section or a seat among the idle ones.
    #expect(groups.listAFK.isEmpty)
    #expect(groups.listOrder().map(\.id) == ["claude", "busy", "new", "old", "loose"])
    #expect(groups.listOrder(collapsed: ["/Hopper"]).map(\.id) == ["claude", "busy", "loose"])
    // The office still has them at their desks.
    #expect(groups.code.contains { $0.id == "busy" })
}

@Test func ageReadsLikeASidebarRow() {
    let now = Date(timeIntervalSince1970: 1_000_000)

    #expect(RelativeAge.short(since: now.addingTimeInterval(-20), now: now) == "now")
    #expect(RelativeAge.short(since: now.addingTimeInterval(-300), now: now) == "5m")
    #expect(RelativeAge.short(since: now.addingTimeInterval(-7200), now: now) == "2h")
    #expect(RelativeAge.short(since: now.addingTimeInterval(-86400 * 3), now: now) == "3d")
    #expect(RelativeAge.short(since: now.addingTimeInterval(-86400 * 70), now: now) == "2mo")
}

@Test func projectIconComesFromTheSameFilesAsT3Code() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(
        at: root.appending(path: "public"), withIntermediateDirectories: true)
    try FileManager.default.createDirectory(
        at: root.appending(path: "assets"), withIntermediateDirectories: true)
    #expect(ProjectIcon.find(inProject: root.path) == nil)

    // The list's order decides: public/favicon.ico comes before assets/icon.png.
    FileManager.default.createFile(
        atPath: root.appending(path: "assets/icon.png").path, contents: Data())
    FileManager.default.createFile(
        atPath: root.appending(path: "public/favicon.ico").path, contents: Data())

    #expect(ProjectIcon.find(inProject: root.path)?.lastPathComponent == "favicon.ico")
}

@Suite struct SessionFilterTests {
    @Test func filtersByState() {
        func session(_ activity: AgentActivity) -> AgentSession {
            AgentSession(
                id: "x", cwd: "/p", activity: activity, startedAt: .now, updatedAt: .now)
        }
        #expect(SessionFilter.working.matches(session(.thinking)))
        #expect(!SessionFilter.working.matches(session(.idle)))
        #expect(SessionFilter.waiting.matches(session(.waitingForUser)))
        #expect(SessionFilter.done.matches(session(.finished)))
        #expect(SessionFilter.all.matches(session(.idle)))
    }
}

@Test func sameProjectNameOnTwoComputersStaysTwoGroups() {
    var here = t3("here", project: "Web", age: 5, .thinking)
    here.environment = "Mac"
    var there = t3("there", project: "Web", age: 10, .thinking)
    there.environment = "PT-DESCALEIRA"
    let groups = SessionGroups([here, there])

    #expect(groups.t3Projects.map(\.environment) == ["Mac", "PT-DESCALEIRA"])
    #expect(groups.t3Projects.map(\.id) == ["Mac/Web", "PT-DESCALEIRA/Web"])
    #expect(groups.listOrder(collapsed: ["Mac/Web"]).map(\.id) == ["there"])
}
