import AppKit
import GamutCore
import SwiftUI

/// The reply box of a T3 Code thread once Gamut is connected: attachments, a model picker,
/// stop, and send as a queued message or as a steer, like T3 Code's own composer.
struct T3ComposerView: View {
    @Bindable var model: NotchModel
    let session: AgentSession
    @FocusState private var focused: Bool
    @State private var showPicker = false

    private var threadID: String? { T3Threads.threadID(of: session) }
    private var running: Bool { session.activity.isWorking }
    private var canSend: Bool {
        AgentReply.normalizedPrompt(model.replyDraft) != nil || model.quote.attached != nil
            || !model.composerAttachments.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !model.composerAttachments.isEmpty { attachmentRow }
            HStack(spacing: 8) {
                Button(action: attach) {
                    Image(systemName: "paperclip")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .buttonStyle(.notch)
                .help("Attach files")
                .accessibilityLabel("Attach files")
                TextField(placeholder, text: $model.replyDraft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(.white)
                    .lineLimit(1...4)
                    .focused($focused)
                    .onChange(of: focused) { _, now in if now { NSApp.activate() } }
                    .onSubmit { send(running ? .steer : .auto) }
                if running {
                    circle("stop.fill", fill: Color(hex: 0xF87171), help: "Stop", action: stop)
                    if canSend {
                        circle(
                            "text.line.last.and.arrowtriangle.forward", fill: .white.opacity(0.85),
                            help: "Queue for after this turn"
                        ) { send(.queue) }
                        circle("arrow.up", fill: T3Status.working, help: "Steer now") {
                            send(.steer)
                        }
                    }
                } else {
                    circle("arrow.up", fill: T3Status.working, help: "Send") { send(.auto) }
                        .disabled(!canSend)
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, 5)
            .padding(.vertical, 5)
            .background(Capsule().fill(.white.opacity(0.09)))
            HStack(spacing: 8) {
                modelMenu
                Spacer()
                if let error = model.replyError {
                    Text(error).font(.system(size: 10)).foregroundStyle(Color(hex: 0xF87171))
                        .lineLimit(1)
                    if error == T3MCP.needsFullAccess {
                        Button("Reconnect") { model.t3Control?.reconnect() }
                            .buttonStyle(.notch)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule().fill(.white.opacity(0.92)))
                    }
                }
            }
            .padding(.leading, 12)
        }
        .onAppear { if let id = threadID { model.t3Control?.loadSelection(threadID: id) } }
        .overlay(alignment: .bottomLeading) {
            if showPicker {
                ModelPickerView(
                    providers: model.t3Providers, selection: selection, onPick: pick,
                    onClose: { showPicker = false }
                )
                .offset(y: -32)
                .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .bottomLeading)))
            }
        }
        .animation(.easeOut(duration: 0.12), value: showPicker)
    }

    private var placeholder: String {
        running ? "Steer \(session.projectName)…" : "Message \(session.projectName)…"
    }

    private func circle(
        _ symbol: String, fill: Color, help: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 24, height: 24)
                .background(Circle().fill(fill))
        }
        .buttonStyle(.notch)
        .help(help)
        .accessibilityLabel(help)
    }

    private var attachmentRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(model.composerAttachments) { item in
                    HStack(spacing: 5) {
                        if let thumbnail = item.thumbnail {
                            Image(nsImage: thumbnail).resizable().scaledToFill()
                                .frame(width: 22, height: 22)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        } else {
                            Image(systemName: "doc").font(.system(size: 11))
                        }
                        Text(item.name).font(.system(size: 10)).lineLimit(1)
                        Button {
                            model.composerAttachments.removeAll { $0 == item }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }
                        .buttonStyle(.notch)
                        .accessibilityLabel("Remove \(item.name)")
                    }
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(5)
                    .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
        .scrollIndicators(.never)
    }

    // MARK: Model picker

    private var selection: T3Selection? {
        model.t3Selection
            ?? session.providerInstance.map {
                T3Selection(provider: $0, model: session.model ?? "", effort: session.effort)
            }
    }

    private var modelMenu: some View {
        Button {
            showPicker.toggle()
        } label: {
            HStack(spacing: 4) {
                ProviderMark(driver: currentDriver, tint: nil, size: 10)
                Text(modelLabel)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 8))
            }
            .font(.system(size: 11))
            .foregroundStyle(.white.opacity(0.6))
        }
        .buttonStyle(.notch)
        .disabled(model.t3Providers.isEmpty)
    }

    private var currentDriver: String {
        model.t3Providers.first { $0.id == selection?.provider }?.driver ?? "claudeAgent"
    }

    private var modelLabel: String {
        guard let selection, !selection.model.isEmpty else { return "Model" }
        let name =
            model.t3Providers.first { $0.id == selection.provider }?.models
            .first { $0.id == selection.model }?.label ?? T3Providers.modelName(selection.model)
        return selection.effort.map { "\(name) · \(T3Providers.effortLabel($0))" } ?? name
    }

    private func pick(
        _ provider: T3ProviderChoice, _ choice: T3ModelChoice, _ effort: String?,
        _ ultracode: Bool
    ) {
        guard let id = threadID else { return }
        model.t3Control?.choose(
            provider: provider.id, model: choice.id, effort: effort,
            ultracode: ultracode && choice.hasUltracode, threadID: id)
    }

    // MARK: Actions

    private func attach() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        NSApp.activate()
        guard panel.runModal() == .OK else { return }
        model.composerAttachments.append(
            contentsOf: panel.urls.compactMap(ComposerAttachment.file(at:)))
    }

    private func stop() {
        if let id = threadID { model.t3Control?.stop(threadID: id) }
    }

    private func send(_ mode: T3SendMode) {
        guard let id = threadID else { return }
        let quote = model.quote.attached
        guard
            let text = AgentReply.withQuote(
                quote?.text, note: quote?.note ?? "", reply: model.replyDraft)
                ?? (model.composerAttachments.isEmpty ? nil : "")
        else { return }
        let attachments = model.composerAttachments
        model.replyDraft = ""
        model.quote = QuoteState()
        model.composerAttachments = []
        model.t3Control?.send(text, mode: mode, attachments: attachments, threadID: id)
    }
}

/// Asks the user to approve Gamut in T3 Code, which unlocks stop, steer, attachments and
/// the model picker.
struct T3ConnectBanner: View {
    let model: NotchModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "link").font(.system(size: 11))
                Text(
                    "Connect Gamut to T3 Code to list the threads of your other computers, and to stop, steer, attach files and switch models. Choose Full access on the page that opens."
                )
                .font(.system(size: 11))
                .lineLimit(2)
                Spacer(minLength: 4)
                Button(model.t3SignInCode == nil ? "Connect" : "Waiting…") {
                    model.t3Control?.connect()
                }
                .buttonStyle(.notch)
                .disabled(model.t3SignInCode != nil)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.black)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(.white.opacity(0.92)))
            }
            if let code = model.t3SignInCode {
                HStack(spacing: 8) {
                    Text("If the page asks for a sign-in code, paste this (already copied):")
                        .font(.system(size: 10))
                    Text(code)
                        .font(.system(size: 10, design: .monospaced))
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 5))
                }
            }
            if let error = model.replyError {
                Text(error).font(.system(size: 10)).foregroundStyle(Color(hex: 0xF87171))
            }
        }
        .foregroundStyle(.white.opacity(0.7))
        .padding(10)
        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
    }
}
