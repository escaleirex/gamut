import AppKit
import GamutCore
import SwiftUI

/// The recent conversation of one coding agent session, read from its transcript.
struct ConversationView: View {
    @Bindable var model: NotchModel
    let session: AgentSession

    private var messages: [TranscriptMessage] { model.transcript }
    @FocusState private var replyFocused: Bool
    @State private var showSubagents = false
    private var replying: Bool { model.replyingSessionIDs.contains(session.id) }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    model.selectedSessionID = nil
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(.white.opacity(0.1)))
                }
                .buttonStyle(.plain)
                AgentAvatar(session: session, style: model.settings.characters)
                    .scaleEffect(0.8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(session.projectName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    HStack(spacing: 6) {
                        StatusDot(activity: session.activity, isT3: session.provider == .t3)
                        Text(session.statusText)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.6))
                        if let modelName = session.model {
                            Text(
                                "· "
                                    + (session.effort.map {
                                        "\(modelName) · \(T3Providers.effortLabel($0))"
                                    }
                                        ?? modelName)
                            )
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.4))
                        }
                    }
                }
                Spacer()
                if session.provider == .t3, !model.t3Subagents.isEmpty {
                    Button {
                        showSubagents.toggle()
                    } label: {
                        RobotGlyph()
                            .frame(width: 26, height: 26)
                            .background(
                                Circle().fill(.white.opacity(showSubagents ? 0.22 : 0.1))
                            )
                            .overlay(alignment: .topTrailing) {
                                Text("\(model.t3Subagents.count)")
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 4)
                                    .background(Capsule().fill(T3Status.working))
                                    .offset(x: 4, y: -3)
                            }
                    }
                    .buttonStyle(.plain)
                    .help("Subagents")
                    .accessibilityLabel("Subagents")
                }
                if let link = session.link {
                    Button {
                        model.onOpenLink(link)
                    } label: {
                        Image(systemName: "arrow.up.forward.app")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.8))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(.white.opacity(0.1)))
                    }
                    .buttonStyle(.plain)
                    .help("Open in \(session.provider.name)")
                    .accessibilityLabel("Open in \(session.provider.name)")
                }
            }

            if session.provider == .t3, session.activity == .waitingForUser,
                let link = session.link
            {
                HStack {
                    Text("Waiting for your answer in T3 Code.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color(hex: 0xF5B544))
                    Spacer()
                    Button("Open in T3 Code") { model.onOpenLink(link) }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .padding(10)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            }

            if let prompt = session.permission, prompt.requestID != nil {
                PermissionCard(model: model, session: session, prompt: prompt)
                    .padding(10)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            }

            Group {
                if showSubagents, session.provider == .t3 {
                    ScrollView { SubagentList(subagents: model.t3Subagents) }
                        .scrollIndicators(.never)
                } else if messages.isEmpty {
                    Text(emptyConversation)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.5))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    if model.renderingStill {
                        bubbles.frame(maxHeight: .infinity, alignment: .top)
                    } else {
                        // One scroll view for every length: switching between two views would rebuild
                        // the text views and drop the user's selection. A short conversation stays at
                        // the top; a long one opens pinned to the bottom.
                        GeometryReader { proxy in
                            ScrollViewReader { reader in
                                ScrollView {
                                    VStack(spacing: 0) {
                                        bubbles
                                        Color.clear.frame(height: 1).id("bottom")
                                    }
                                    .frame(minHeight: proxy.size.height, alignment: .top)
                                }
                                .defaultScrollAnchor(.bottom)
                                .scrollIndicators(.never)
                                .onChange(of: messages.last?.id) { _, _ in
                                    withAnimation { reader.scrollTo("bottom", anchor: .bottom) }
                                }
                            }
                        }
                    }
                }

            }
            .overlay(alignment: .bottomTrailing) { quotePill }

            if model.settings.replyFromPanel, session.provider == .claude || session.provider == .t3
            {
                quoteArea
                if session.provider == .t3, model.t3Connected {
                    T3ComposerView(model: model, session: session)
                } else {
                    if session.provider == .t3 { T3ConnectBanner(model: model) }
                    replyBar
                }
            }
        }
    }

    /// Consecutive tool calls fold into one block, as in T3 Code's work log.
    private struct Block: Identifiable {
        let id: String
        let message: TranscriptMessage
        var tools: [TranscriptMessage] = []
    }

    private var blocks: [Block] {
        var blocks: [Block] = []
        for message in messages {
            if message.role == .tool {
                if var last = blocks.last, !last.tools.isEmpty {
                    last.tools.append(message)
                    blocks[blocks.count - 1] = last
                } else {
                    blocks.append(
                        Block(id: "tools:" + message.id, message: message, tools: [message]))
                }
            } else {
                blocks.append(Block(id: message.id, message: message))
            }
        }
        return blocks
    }

    private var bubbles: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(blocks) { block in
                if block.tools.isEmpty {
                    MessageBubble(message: block.message)
                } else {
                    ToolGroup(
                        tools: block.tools,
                        active: block.id == blocks.last?.id && session.activity.isWorking)
                }
            }
        }
        .padding(.vertical, 4)
        .environment(\.onTextSelection, selectionHandler)
    }

    private var emptyConversation: String {
        if session.provider == .t3 { return "Loading conversation…" }
        if !session.provider.supportsTranscript {
            return "Open \(session.provider.name) to read the conversation."
        }
        return session.transcriptPath == nil
            ? "No transcript yet: it appears after the session's next event."
            : "Loading conversation…"
    }

    @FocusState private var noteFocused: Bool

    private var selectionHandler: (@MainActor (String?) -> Void)? {
        if model.renderingStill { return nil }
        return { [model] text in
            if let text {
                model.quote.selection = text
            } else {
                // A click on the Quote button may clear the selection first.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(300))
                    if model.quote.composing == nil { model.quote.selection = nil }
                }
            }
        }
    }

    /// Select text in an answer, tap Quote, add a note: the quote rides along with the reply.
    @ViewBuilder private var quoteArea: some View {
        if let composing = model.quote.composing {
            VStack(alignment: .leading, spacing: 6) {
                quotedText(composing)
                HStack(spacing: 8) {
                    TextField("Add a comment…", text: $model.quote.note)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .focused($noteFocused)
                        .onChange(of: noteFocused) { _, focused in
                            if focused { NSApp.activate() }
                        }
                        .onSubmit(attachQuote)
                    Button("Cancel") { model.quote = QuoteState() }
                        .buttonStyle(.plain)
                        .foregroundStyle(.white.opacity(0.5))
                    Button("OK", action: attachQuote)
                        .buttonStyle(.plain)
                        .fontWeight(.semibold)
                        .foregroundStyle(.white)
                }
                .font(.system(size: 12))
            }
            .padding(10)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            .onAppear { noteFocused = true }
        } else if let attached = model.quote.attached {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    quotedText(attached.text)
                    if let note = AgentReply.normalizedPrompt(attached.note) {
                        Text(note).font(.system(size: 12)).foregroundStyle(.white)
                    }
                }
                Button {
                    model.quote.attached = nil
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.5))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove quote")
            }
            .padding(10)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    /// Floats over the conversation instead of taking room: making space for it would shift the
    /// text under the pointer in the middle of a drag-selection.
    @ViewBuilder private var quotePill: some View {
        if let selection = model.quote.selection, model.quote.composing == nil,
            model.quote.attached == nil
        {
            Button {
                model.quote.composing = selection
                model.quote.note = ""
            } label: {
                Label("Quote", systemImage: "quote.opening")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(.white.opacity(0.92)))
                    .shadow(color: .black.opacity(0.4), radius: 6)
            }
            .buttonStyle(.plain)
            .padding(8)
            .transition(.opacity)
        }
    }

    private func quotedText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(.white.opacity(0.6))
            .lineLimit(2)
            .padding(.leading, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                Rectangle().fill(.white.opacity(0.35)).frame(width: 2)
            }
    }

    private func attachQuote() {
        guard let text = model.quote.composing else { return }
        model.quote.attached = (text, model.quote.note)
        model.quote.composing = nil
        model.quote.selection = nil
        model.quote.note = ""
    }

    private var replyBar: some View {
        let canReply = AgentReply.canReply(to: session) && !replying
        let agent = session.provider == .t3 ? "T3 Code" : "Claude"
        let placeholder =
            replying
            ? "\(agent) is working on your message…"
            : canReply
                ? "Reply to \(session.projectName)…" : "\(agent) is busy; reply when it stops"
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if model.renderingStill {
                    Text(placeholder)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.4))
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    TextField(placeholder, text: $model.replyDraft, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .lineLimit(1...3)
                        .disabled(!canReply)
                        .focused($replyFocused)
                        // Dictation and paste tools type into the frontmost app, and the panel
                        // alone never makes Gamut frontmost.
                        .onChange(of: replyFocused) { _, focused in
                            if focused { NSApp.activate() }
                        }
                        .onSubmit(send)
                }
                Button(action: send) {
                    Image(systemName: replying ? "hourglass" : "arrow.up")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(ClaudeLook.orange))
                }
                .buttonStyle(.plain)
                .disabled(
                    !canReply
                        || (AgentReply.normalizedPrompt(model.replyDraft) == nil
                            && model.quote.attached == nil)
                )
            }
            .padding(.leading, 12)
            .padding(.trailing, 5)
            .padding(.vertical, 5)
            .background(Capsule().fill(.white.opacity(0.09)))
            if let error = model.replyError {
                Text(error)
                    .font(.system(size: 10))
                    .foregroundStyle(Color(hex: 0xF87171))
                    .lineLimit(1)
                    .padding(.leading, 12)
            }
        }
    }

    private func send() {
        let quote = model.quote.attached
        guard
            let prompt = AgentReply.withQuote(
                quote?.text, note: quote?.note ?? "", reply: model.replyDraft)
        else { return }
        model.quote = QuoteState()
        model.onReply(prompt, session)
    }
}

/// A run of tool calls: open while the agent is still using tools, folded to one line once it
/// moves on, like T3 Code's work log. Tapping the header opens it either way.
private struct ToolGroup: View {
    let tools: [TranscriptMessage]
    let active: Bool
    @State private var toggled = false

    private var open: Bool { active != toggled }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                toggled.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: open ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8, weight: .bold))
                        .frame(width: 12)
                    Text(
                        active
                            ? "Working…" : "Used \(tools.count) tool\(tools.count == 1 ? "" : "s")"
                    )
                    .font(.system(size: 11, weight: .medium))
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.white.opacity(0.5))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                ForEach(tools) { MessageBubble(message: $0) }
                    .padding(.leading, 18)
            }
        }
        .animation(.easeOut(duration: 0.18), value: open)
    }
}

private struct MessageBubble: View {
    let message: TranscriptMessage
    @State private var expanded = false

    var body: some View {
        switch message.role {
        case .user:
            HStack {
                Spacer(minLength: 80)
                Text(Markdown.attributed(message.text))
                    .font(.system(size: 12))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(.white.opacity(0.09)))
            }
        case .assistant:
            // Like T3 Code: the answer is plain text on the page, not a bubble.
            MarkdownText(text: message.text)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.92))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 2)
        case .tool:
            VStack(alignment: .leading, spacing: 4) {
                Button {
                    if message.detail != nil { expanded.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: icon)
                            .font(.system(size: 9, weight: .semibold))
                            .frame(width: 12)
                        Text(message.tool ?? "Tool").fontWeight(.semibold)
                        Text(message.text).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 0)
                        if message.detail != nil {
                            Image(systemName: expanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 8, weight: .bold))
                        }
                    }
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.55))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if expanded, let detail = message.detail {
                    Text(detail)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.5))
                        .textSelection(.enabled)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.06)))
                }
            }
        }
    }

    private var icon: String {
        switch message.tool {
        case "Bash": "terminal"
        case "Read": "doc.text"
        case "Edit", "Write", "MultiEdit": "pencil"
        case "Search", "WebSearch", "WebFetch": "globe"
        case "Grep", "Glob": "magnifyingglass"
        default: "wrench.and.screwdriver"
        }
    }
}

/// The subagents of a T3 Code thread: what each was asked and what it answered. Read-only,
/// as in T3 Code itself.
private struct SubagentList: View {
    let subagents: [T3Subagent]
    @State private var open: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Subagents")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.4))
            ForEach(subagents) { agent in
                VStack(alignment: .leading, spacing: 4) {
                    Button {
                        if open.contains(agent.id) {
                            open.remove(agent.id)
                        } else {
                            open.insert(agent.id)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(agent.isRunning ? T3Status.working : T3Status.done)
                                .frame(width: 6, height: 6)
                            Text(agent.title).lineLimit(1)
                            Spacer(minLength: 0)
                            if let model = agent.model {
                                Text(
                                    agent.effort.map { "\(model) · \(T3Providers.effortLabel($0))" }
                                        ?? model
                                )
                                .foregroundStyle(.white.opacity(0.4))
                            }
                            Image(
                                systemName: open.contains(agent.id) ? "chevron.up" : "chevron.down"
                            )
                            .font(.system(size: 8, weight: .bold))
                        }
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.75))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if open.contains(agent.id) {
                        Text(
                            agent.result ?? (agent.isRunning ? "Still working…" : "No answer yet.")
                        )
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.65))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.06)))
            }
        }
    }
}

/// A small robot head: the button that opens a thread's subagents.
private struct RobotGlyph: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .stroke(.white.opacity(0.85), lineWidth: 1.4)
                .frame(width: 13, height: 10)
                .offset(y: 1.5)
            HStack(spacing: 3.5) {
                Circle().frame(width: 2.4, height: 2.4)
                Circle().frame(width: 2.4, height: 2.4)
            }
            .foregroundStyle(.white.opacity(0.85))
            .offset(y: 1.5)
            Rectangle().fill(.white.opacity(0.85)).frame(width: 1.4, height: 3).offset(y: -5)
            Circle().fill(.white.opacity(0.85)).frame(width: 2.6, height: 2.6).offset(y: -7)
        }
    }
}
