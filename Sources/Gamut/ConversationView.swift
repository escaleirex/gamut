import GamutCore
import SwiftUI

/// The recent conversation of one coding agent session, read from its transcript.
struct ConversationView: View {
    @Bindable var model: NotchModel
    let session: AgentSession

    private var messages: [TranscriptMessage] { model.transcript }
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
                    }
                }
                Spacer()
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

            if messages.isEmpty {
                Text(emptyConversation)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    // A short conversation sits still; a long one scrolls, pinned to the bottom.
                    ViewThatFits(in: .vertical) {
                        bubbles.frame(maxHeight: .infinity, alignment: .top)
                        ScrollView { bubbles }
                            .defaultScrollAnchor(.bottom)
                    }
                    .scrollIndicators(.never)
                    .onAppear { proxy.scrollTo(messages.last?.id, anchor: .bottom) }
                    .onChange(of: messages.last?.id) { _, last in
                        withAnimation { proxy.scrollTo(last, anchor: .bottom) }
                    }
                }
            }

            if model.settings.replyFromPanel, session.provider == .claude || session.provider == .t3
            {
                replyBar
            }
        }
    }

    private var bubbles: some View {
        VStack(spacing: 6) {
            ForEach(messages) { MessageBubble(message: $0) }
        }
        .padding(.vertical, 4)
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
                .disabled(!canReply || AgentReply.normalizedPrompt(model.replyDraft) == nil)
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
        guard let prompt = AgentReply.normalizedPrompt(model.replyDraft) else { return }
        model.onReply(prompt, session)
    }
}

private struct MessageBubble: View {
    let message: TranscriptMessage

    var body: some View {
        switch message.role {
        case .user:
            HStack {
                Spacer(minLength: 80)
                MarkdownText(text: message.text)
                    .font(.system(size: 12))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(hex: 0x3E63DD)))
            }
        case .assistant:
            HStack {
                MarkdownText(text: message.text)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(.white.opacity(0.09)))
                Spacer(minLength: 80)
            }
        case .tool:
            HStack(spacing: 6) {
                Image(systemName: "chevron.right.2")
                    .font(.system(size: 8, weight: .bold))
                Text(message.text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer()
            }
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(Color(hex: 0x4ADE80, opacity: 0.75))
            .padding(.leading, 6)
        }
    }
}
