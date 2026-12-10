import GamutCore
import SwiftUI

/// Opened with a double tap: who is doing what, as a list or as an office.
struct AgentsPanelView: View {
    let model: NotchModel

    private var working: Int { model.sessions.filter { $0.activity.isWorking }.count }

    var body: some View {
        VStack(spacing: 0) {
            // Header lives on the ears around the hardware notch.
            HStack(spacing: 0) {
                TabSwitcher(
                    tab: model.tab, sessions: model.sessions.count, staged: model.staged.count,
                    select: model.select
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: model.geometry.notch.width)
                HStack(spacing: 12) {
                    if model.tab == .sessions {
                        StatusSummary(
                            working: working, waiting: model.waitingCount,
                            settled: model.settings.showT3 ? model.t3SettledCount : 0)
                        Button(action: model.openNewSession) {
                            Image(systemName: "plus")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white.opacity(0.7))
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.notch)
                        .help("New Claude Code session")
                    }
                    if model.tab == .home {
                        if model.homeEditing {
                            Button("Reset") { model.settings.homeLayout = HomeLayout.standard }
                                .buttonStyle(.notch)
                                .font(.system(size: 12))
                                .foregroundStyle(.white.opacity(0.6))
                                .help("Back to the standard layout")
                        }
                        Button {
                            model.homeEditing.toggle()
                        } label: {
                            Group {
                                if model.homeEditing {
                                    Text("Done").font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 10).padding(.vertical, 3)
                                        .background(Capsule().fill(Brand.lavender))
                                } else {
                                    Image(systemName: "square.grid.2x2")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.white.opacity(0.7))
                                        .frame(width: 22, height: 22)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.notch)
                        .help(model.homeEditing ? "Done customizing" : "Customize Home")
                    }
                    PanelMenu(model: model)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 16)
            .frame(height: max(model.geometry.notch.height, 32))

            // The old page fades out as the new one fades in.
            ZStack {
                Group {
                    switch model.tab {
                    case .sessions:
                        if let session = model.selectedSession {
                            if session.kind == .chat {
                                ClaudeChatReplyView(model: model, session: session)
                            } else {
                                ConversationView(model: model, session: session)
                            }
                        } else if model.newSessionOpen {
                            NewSessionView(model: model)
                        } else {
                            SessionsListView(model: model)
                        }
                    case .home:
                        HomeView(model: model)
                    case .playing:
                        PlayingPageView(model: model)
                    case .files:
                        FilesView(model: model)
                    case .clipboard:
                        ClipboardView(model: model)
                    case .notes:
                        NotesView(model: model)
                    case .usage:
                        UsageView(accounts: model.usageAccounts, instances: model.providerInstances)
                    }
                }
                .id(model.tab)
                .transition(.opacity)
            }
            .animation(.easeInOut(duration: 0.2), value: model.tab)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
    }
}

private struct TabSwitcher: View {
    let tab: AgentsTab
    let sessions: Int
    let staged: Int
    let select: (AgentsTab) -> Void
    @Namespace private var highlight
    @Environment(\.stillRender) private var still
    /// Where each tab sits in the bar, to follow a finger dragged across it.
    @State private var frames: [AgentsTab: CGRect] = [:]
    /// The pointer's x in the bar while the highlight is being dragged along it.
    @State private var dragX: CGFloat?

    /// SF Symbols has no robot; this name draws one (see `RobotIcon`).
    private static let robot = "robot"

    private static let pages: [(tab: AgentsTab, title: String, symbol: String)] = [
        (.home, "Home", "house.fill"),
        (.playing, "Playing", "music.note"),
        (.sessions, "Sessions", Self.robot),
        (.files, "Files", "shippingbox.fill"),
        (.clipboard, "Clipboard", "list.clipboard.fill"),
        (.notes, "Notes", "note.text"),
        (.usage, "Usage", "gauge.with.dots.needle.50percent"),
    ]

    /// The open page's title goes first; where the ear beside the notch is too narrow for it,
    /// every page is just an icon.
    var body: some View {
        ViewThatFits(in: .horizontal) {
            bar(titled: true)
            bar(titled: false)
        }
    }

    private func bar(titled: Bool) -> some View {
        HStack(spacing: 2) {
            ForEach(Self.pages, id: \.tab) {
                item($0.tab, title: $0.title, symbol: $0.symbol, titled: titled)
            }
        }
        .padding(3)
        // Behind the icons, above the bar's own surface.
        .background(alignment: .topLeading) {
            if let dragX, let pill = dragPill(at: dragX) {
                highlightPill
                    .frame(width: pill.width, height: pill.height)
                    .scaleEffect(1.08)
                    .offset(x: pill.minX, y: pill.minY)
                    .allowsHitTesting(false)
            }
        }
        .glassSurface(Capsule(), fallback: 0.08)
        .coordinateSpace(name: "tabs")
        // Drag along the bar: the highlight follows the pointer and the tab under it opens on
        // release, so the pages don't swap (and the bar doesn't reflow) under the finger.
        .simultaneousGesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .named("tabs"))
                .onChanged { drag in
                    if dragX == nil {
                        withAnimation(.spring(duration: 0.25, bounce: 0.3)) {
                            dragX = drag.location.x
                        }
                    } else {
                        dragX = drag.location.x
                    }
                }
                .onEnded { drag in
                    let target = nearestTab(to: drag.location.x)
                    withAnimation(.spring(duration: 0.35, bounce: 0.2)) {
                        dragX = nil
                        if let target, target != tab { select(target) }
                    }
                }
        )
        // Titles open and close as the highlight slides to the new tab.
        .animation(.snappy(duration: 0.28), value: tab)
    }

    /// The tabs left to right, with their frames.
    private var placed: [(tab: AgentsTab, frame: CGRect)] {
        Self.pages.compactMap { page in frames[page.tab].map { (page.tab, $0) } }
    }

    private func nearestTab(to x: CGFloat) -> AgentsTab? {
        placed.min { abs($0.frame.midX - x) < abs($1.frame.midX - x) }?.tab
    }

    /// The dragged highlight: centred on the pointer, as wide as the tab under it, blending
    /// between neighbours' widths so it grows and shrinks smoothly on the way.
    private func dragPill(at x: CGFloat) -> CGRect? {
        let tabs = placed
        guard let first = tabs.first, let last = tabs.last else { return nil }
        let center = min(max(x, first.frame.midX), last.frame.midX)
        var width = first.frame.width
        for (left, right) in zip(tabs, tabs.dropFirst())
        where center >= left.frame.midX && center <= right.frame.midX {
            let t = (center - left.frame.midX) / max(right.frame.midX - left.frame.midX, 1)
            width = left.frame.width + (right.frame.width - left.frame.width) * t
        }
        return CGRect(
            x: center - width / 2, y: first.frame.minY, width: width, height: first.frame.height)
    }

    private var highlightPill: some View {
        Capsule().fill(.clear)
            .glassSurface(
                Capsule(), fallback: 1, fallbackColor: Brand.lavender,
                tint: Brand.lavender, tintOpacity: 0.75
            )
            .matchedGeometryEffect(id: "tab", in: highlight)
    }

    private func icon(_ symbol: String) -> Image {
        symbol == Self.robot ? Image(nsImage: RobotIcon.image) : Image(systemName: symbol)
    }

    private func count(_ value: AgentsTab) -> Int {
        switch value {
        case .sessions: sessions
        case .files: staged
        default: 0
        }
    }

    /// Seven tabs don't fit the ear beside the notch with titles, so only the open one has a
    /// title; the others show their icon (and a count where there is one).
    private func item(_ value: AgentsTab, title: String, symbol: String, titled: Bool)
        -> some View
    {
        let selected = tab == value
        let badge = count(value)
        return Button {
            withAnimation(.snappy(duration: 0.2)) { select(value) }
        } label: {
            Group {
                if selected && titled {
                    Label {
                        Text(badge > 0 ? "\(title) \(badge)" : title)
                    } icon: {
                        icon(symbol)
                    }
                } else if badge > 0 {
                    Label {
                        Text("\(badge)")
                    } icon: {
                        icon(symbol)
                    }
                } else {
                    icon(symbol)
                }
            }
            .font(.system(size: 11, weight: .semibold))
            .lineLimit(1).fixedSize()
            .foregroundStyle(
                selected && dragX == nil
                    ? (Glass.isAvailable(still: still) ? .white : .black) : .white.opacity(0.7)
            )
            .padding(.horizontal, selected && titled ? 10 : 8)
            .padding(.vertical, 4)
            .background {
                // While dragged, the highlight lives in the bar's overlay instead.
                if selected && dragX == nil { highlightPill }
            }
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .named("tabs"))
            } action: {
                frames[value] = $0
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.notch)
        .help(title)
    }
}

private struct StatusSummary: View {
    let working: Int
    let waiting: Int
    /// Threads T3 Code has settled.
    let settled: Int

    var body: some View {
        HStack(spacing: 10) {
            if waiting > 0 {
                badge("\(waiting) waiting", color: T3Status.waiting)
            }
            badge("\(working) working", color: T3Status.working)
            if settled > 0 {
                badge("\(settled) settled", color: .white.opacity(0.3))
                    .help("Threads T3 Code has settled")
            }
        }
    }

    private func badge(_ text: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text)
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.white.opacity(0.75))
    }
}

/// Settings, hooks and quitting: Gamut has no Dock icon or menu bar item.
private struct PanelMenu: View {
    let model: NotchModel

    var body: some View {
        if model.renderingStill {
            icon
        } else {
            menu
        }
    }

    private var icon: some View {
        Image(systemName: "gearshape.fill")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white.opacity(0.7))
            .frame(width: 22, height: 22)
            .contentShape(Rectangle())
    }

    private var menu: some View {
        Menu {
            Button("Settings…", action: model.onOpenSettings)
            Button("Hide Agent Details") { model.settings.privacyMode = true }
            Divider()
            ForEach(AgentProvider.hooked, id: \.self) { provider in
                if model.installedHooks.contains(provider) {
                    Button("Remove \(provider.name) Hooks") { model.onRemoveHooks(provider) }
                } else {
                    Button("Install \(provider.name) Hooks") { model.onInstallHooks(provider) }
                }
            }
            Divider()
            Button("Quit Gamut") { NSApp.terminate(nil) }
        } label: {
            icon
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}

struct SessionsListView: View {
    let model: NotchModel

    private var groups: SessionGroups {
        SessionGroups(model.sessions.filter(model.sessionFilter.matches))
    }

    var body: some View {
        if model.sessions.isEmpty {
            emptyState
        } else {
            VStack(alignment: .leading, spacing: AgentsLayout.gap) {
                filterBar
                if let error = model.terminalError {
                    Label(error, systemImage: "exclamationmark.circle")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(hex: 0xF5B544))
                }
                // Scroll only when the rows don't fit, so a short list sits still like a widget.
                ScrollViewReader { proxy in
                    ViewThatFits(in: .vertical) {
                        sections.frame(maxHeight: .infinity, alignment: .top)
                        ScrollView { sections }.scrollIndicators(.never)
                    }
                    .onChange(of: model.keyboardSessionID) { _, id in
                        if let id { proxy.scrollTo(id, anchor: .center) }
                    }
                }
            }
        }
    }

    /// Show everything, or only what is working, waiting for you, or done.
    private var filterBar: some View {
        HStack(spacing: 6) {
            ForEach(SessionFilter.allCases, id: \.self) { filter in
                let selected = model.sessionFilter == filter
                Button {
                    model.sessionFilter = filter
                } label: {
                    Text(filter.rawValue)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(selected ? .black : .white.opacity(0.6))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(selected ? Brand.lavender : .white.opacity(0.08)))
                }
                .buttonStyle(.notch)
            }
            Spacer()
        }
    }

    private var sections: some View {
        VStack(alignment: .leading, spacing: AgentsLayout.sectionGap) {
            ForEach(SessionGroups.sectionProviders, id: \.self) { provider in
                section(
                    provider.name, symbol: "terminal",
                    sessions: groups.code(for: provider))
            }
            ForEach(groups.t3Projects) { project in
                projectSection(project)
            }
            section("Chats", symbol: "bubble.left.and.bubble.right", sessions: groups.chats)
            section("AFK", symbol: "moon.zzz", sessions: groups.listAFK)
        }
    }

    /// A T3 Code project, folded open or shut like in its sidebar.
    @ViewBuilder
    private func projectSection(_ project: SessionGroups.ProjectGroup) -> some View {
        let collapsed = model.collapsedProjects.contains(project.name)
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.snappy) {
                    if collapsed {
                        model.collapsedProjects.remove(project.name)
                    } else {
                        model.collapsedProjects.insert(project.name)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    ProjectBadge(name: project.name, icon: project.icon, size: 18)
                    Text(project.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    Text("\(project.sessions.count)")
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.35))
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.4))
                        .rotationEffect(.degrees(collapsed ? -90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.notch)
            .accessibilityLabel("\(project.name), \(collapsed ? "collapsed" : "expanded")")
            if !collapsed {
                ForEach(project.sessions) { row(for: $0) }
            }
        }
    }

    @ViewBuilder
    private func section(_ title: String, symbol: String, sessions: [AgentSession]) -> some View {
        if !sessions.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Label("\(title) · \(sessions.count)", systemImage: symbol)
                    .font(.system(size: 10, weight: .semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(.white.opacity(0.4))
                ForEach(sessions) { row(for: $0) }
            }
        }
    }

    private func row(for session: AgentSession) -> some View {
        SessionRow(
            session: session, style: model.settings.characters,
            hovering: model.hoveredSessionID == session.id,
            keyboardSelected: model.keyboardSessionID == session.id,
            cost: session.kind == .code && session.provider == .claude
                ? model.bossReport?.sessionCosts[session.id] : nil,
            instances: model.providerInstances,
            hover: { inside in
                if inside {
                    model.hoveredSessionID = session.id
                } else if model.hoveredSessionID == session.id {
                    model.hoveredSessionID = nil
                }
            },
            open: { model.open(session) },
            replyChat: { model.openChatReply(session) },
            openTerminal: {
                if let tab = session.terminalTab { model.onOpenTerminal(tab) }
            },
            dismiss: { withAnimation(.snappy) { model.dismiss(session) } }
        )
        .id(session.id)
    }

    private var emptyStateHint: String {
        if model.installedHooks == [.codex] {
            return "Trust Gamut’s hooks in Codex, then start a session."
        }
        if !model.installedHooks.isEmpty {
            return "Start a local session to see its activity here."
        }
        return "Install hooks for the agents you use."
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 26))
                .foregroundStyle(.white.opacity(0.5))
            Text("No agents running")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
            Text(emptyStateHint)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.55))
            HStack {
                ForEach(AgentProvider.hooked, id: \.self) { provider in
                    if !model.installedHooks.contains(provider) {
                        Button {
                            model.onInstallHooks(provider)
                        } label: {
                            Text("Install \(provider.name) hooks")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(.white))
                        }
                        .buttonStyle(.notch)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct SessionRow: View {
    let session: AgentSession
    let style: GamutSettings.CharacterStyle
    let hovering: Bool
    let keyboardSelected: Bool
    let cost: Double?
    var instances: [String: ProviderInstance] = [:]
    let hover: (Bool) -> Void
    let open: () -> Void
    let replyChat: () -> Void
    let openTerminal: () -> Void
    let dismiss: () -> Void

    private var isWaiting: Bool { session.activity == .waitingForUser }

    /// The model with its provider's mark, in the color the user gave that account.
    private func modelTag(_ model: String) -> some View {
        let instance = session.providerInstance.map {
            T3Providers.instance($0, in: instances)
        }
        return HStack(spacing: 4) {
            ProviderMark(
                driver: instance?.driver ?? "claudeAgent", tint: instance?.tint, size: 10)
            Text(session.effort.map { "\(model) · \(T3Providers.effortLabel($0))" } ?? model)
            // Only worth the room when the user named the account.
            if let name = instance?.displayName { Text("· \(name)") }
        }
        .font(.system(size: 11))
        .foregroundStyle(.white.opacity(0.45))
    }

    /// A T3 Code thread at rest says how long ago it was active, like T3's own sidebar.
    private var statusText: String {
        session.provider == .t3 && session.activity == .idle
            ? RelativeAge.short(since: session.updatedAt) : session.statusText
    }

    /// T3 Code files a session under its project, so the row names the computer instead.
    private var place: String? {
        if session.provider == .t3 { return session.environment }
        return session.kind == .chat ? "Claude app" : session.cwd.map(abbreviated)
    }

    var body: some View {
        HStack(spacing: 12) {
            AgentAvatar(session: session, style: style)
                .overlay {
                    if !session.tasks.isEmpty { TaskRing(fraction: session.tasks.fraction) }
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(session.projectName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                HStack(spacing: 6) {
                    StatusDot(activity: session.activity, isT3: session.provider == .t3)
                    Text(statusText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(isWaiting ? Color(hex: 0xF5B544) : .white.opacity(0.6))
                    if session.provider != .claude && session.provider != .t3 {
                        Text(session.provider.name)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.4))
                    }
                    if !session.tasks.isEmpty {
                        Text(taskSummary)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.4))
                    }
                    if !session.changes.isEmpty {
                        ChangeCounts(changes: session.changes)
                    }
                }
            }
            .lineLimit(1)
            Spacer()
            if let cost {
                Text(cost.formatted(.currency(code: "USD").precision(.fractionLength(2))))
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.55))
                    .help("Today's estimated API cost")
            }
            if place != nil || session.model != nil {
                VStack(alignment: .trailing, spacing: 3) {
                    if let place {
                        Text(place)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.35))
                            .lineLimit(1)
                            .truncationMode(.head)
                    }
                    if let model = session.model { modelTag(model) }
                }
                .frame(maxWidth: 220, alignment: .trailing)
            }
            if hovering {
                if session.kind == .chat {
                    Button(action: replyChat) {
                        Image(systemName: "arrowshape.turn.up.left")
                            .font(.system(size: 11, weight: .semibold))
                            .frame(width: 22, height: 22)
                            .glassSurface(Circle(), fallback: 0.12)
                    }
                    .buttonStyle(.notch)
                    .help("Reply from Gamut")
                    .accessibilityLabel("Reply from Gamut")
                }
                if session.terminalTab != nil {
                    Button(action: openTerminal) {
                        Image(systemName: "terminal")
                            .font(.system(size: 11, weight: .semibold))
                            .frame(width: 22, height: 22)
                            .glassSurface(Circle(), fallback: 0.12)
                    }
                    .buttonStyle(.notch)
                    .help("Open in Terminal")
                    .accessibilityLabel("Open in Terminal")
                }
                Button(action: dismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(width: 22, height: 22)
                        .glassSurface(Circle(), fallback: 0.12)
                }
                .buttonStyle(.notch)
                .help("Remove from the list until it does something new")
            } else {
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    Text(elapsed(since: session.updatedAt, now: timeline.date))
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.45))
                        .frame(width: 22, alignment: .trailing)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    isWaiting
                        ? Color(hex: 0xF59E0B, opacity: 0.14)
                        : .white.opacity(hovering ? 0.1 : 0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    keyboardSelected
                        ? .white.opacity(0.72)
                        : isWaiting ? Color(hex: 0xF59E0B, opacity: 0.5) : .clear)
        )
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture(perform: open)
        .onHover(perform: hover)
        .contextMenu {
            Button(session.kind == .chat ? "Open in Claude" : "Show Conversation", action: open)
            if session.kind == .chat { Button("Reply from Gamut", action: replyChat) }
            if session.terminalTab != nil { Button("Open in Terminal", action: openTerminal) }
            Button("Remove from List", action: dismiss)
        }
    }

    private var taskSummary: String {
        let tasks = session.tasks
        let count = "\(tasks.completed)/\(tasks.total)"
        return tasks.current.map { "· \(count) \($0)" } ?? "· \(count)"
    }

    private func abbreviated(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }

    private func elapsed(since date: Date, now: Date) -> String {
        let seconds = max(Int(now.timeIntervalSince(date)), 0)
        if seconds < 60 { return "\(seconds)s" }
        if seconds < 3600 { return "\(seconds / 60)m" }
        return "\(seconds / 3600)h"
    }
}

/// "· 3 files +120 −14" for what the agent changed since the last prompt.
private struct ChangeCounts: View {
    let changes: ChangeSummary

    var body: some View {
        HStack(spacing: 4) {
            Text(changes.files == 1 ? "· 1 file" : "· \(changes.files) files")
                .foregroundStyle(.white.opacity(0.4))
            Text("+\(changes.added)").foregroundStyle(Color(hex: 0x4ADE80, opacity: 0.8))
            Text("−\(changes.removed)").foregroundStyle(Color(hex: 0xF87171, opacity: 0.8))
        }
        .font(.system(size: 11).monospacedDigit())
    }
}

/// How much of its plan an agent has done, drawn around its avatar.
private struct TaskRing: View {
    let fraction: Double

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.1), lineWidth: 2)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(Color(hex: 0x4ADE80), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(-3)
    }
}

/// The state colours T3 Code uses for its thread status dots (dark theme).
enum T3Status {
    static let working = Brand.sky
    static let waiting = Brand.amber
    static let done = Color(hex: 0x6EE7B7)
}

struct StatusDot: View {
    let activity: AgentActivity
    var isT3 = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !activity.isWorking)) {
            timeline in
            let pulse =
                activity.isWorking
                ? 0.55 + 0.45 * abs(sin(timeline.date.timeIntervalSinceReferenceDate * 3)) : 1
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
                .opacity(pulse)
        }
    }

    private var color: Color {
        if isT3 {
            switch activity {
            case .waitingForUser: return T3Status.waiting
            case .idle, .finished: return T3Status.done
            default: return T3Status.working
            }
        }
        switch activity {
        case .usingTool: return Color(hex: 0x4ADE80)
        case .responding: return ClaudeLook.orange
        case .thinking: return Color(hex: 0x60A5FA)
        case .waitingForUser: return Color(hex: 0xF59E0B)
        case .idle, .finished: return .white.opacity(0.35)
        }
    }
}
