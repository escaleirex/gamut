import AppKit
import SpectrumCore
import SwiftUI

/// Picks an agent, a project and a first prompt, then starts the session there.
struct NewSessionView: View {
    @Bindable var model: NotchModel

    private let columns = [GridItem(.adaptive(minimum: 140), spacing: 6)]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    model.newSessionOpen = false
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(.white.opacity(0.1)))
                }
                .buttonStyle(.plain)
                Text(
                    model.availableAgents.count > 1
                        ? "New session" : "New \(model.newSessionAgent.name) session"
                )
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                Spacer()
                if model.availableAgents.count > 1 {
                    HStack(spacing: 4) {
                        ForEach(model.availableAgents, id: \.self, content: agentButton)
                    }
                }
            }

            LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                ForEach(folders, id: \.self) { path in
                    folderButton(path)
                }
                if model.newSessionAgent != .t3 {
                    otherFolderButton
                }
            }
            if folders.isEmpty {
                Text(emptyHint)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
            }
            Spacer(minLength: 0)
            promptBar
        }
    }

    private var emptyHint: String {
        model.newSessionAgent == .t3
            ? "No projects in T3 Code yet. Add one there first."
            : "No recent folders yet. Choose one."
    }

    private func agentButton(_ agent: NewSession.Agent) -> some View {
        let selected = model.newSessionAgent == agent
        return Button {
            model.chooseNewSessionAgent(agent)
        } label: {
            Text(agent.name)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(selected ? .black : .white.opacity(0.7))
                .padding(.horizontal, 9)
                .frame(height: 22)
                .background(Capsule().fill(selected ? ClaudeLook.orange : .white.opacity(0.09)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var otherFolderButton: some View {
        Button(action: model.onChooseFolder) {
            Label("Other folder…", systemImage: "folder.badge.plus")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(.white.opacity(0.15), style: StrokeStyle(dash: [3]))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Recent folders, plus one picked by hand that isn't among them.
    private var folders: [String] {
        let known = model.newSessionFolders
        guard model.newSessionAgent != .t3, let chosen = model.newSessionDirectory,
            !known.contains(chosen)
        else { return known }
        return [chosen] + known
    }

    private func folderButton(_ path: String) -> some View {
        let selected = model.newSessionDirectory == path
        return Button {
            model.newSessionDirectory = path
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(URL(fileURLWithPath: path).lastPathComponent)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(selected ? .black : .white)
                Text((path as NSString).abbreviatingWithTildeInPath)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(selected ? .black.opacity(0.6) : .white.opacity(0.4))
                    .truncationMode(.head)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? ClaudeLook.orange : .white.opacity(0.07))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var promptBar: some View {
        let agent = model.newSessionAgent
        let placeholder = "What should \(agent.name) do?" + (agent.needsPrompt ? "" : " (optional)")
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if model.renderingStill {
                    Text(placeholder)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.4))
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    TextField(placeholder, text: $model.newSessionPrompt, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .lineLimit(1...3)
                        .onSubmit(model.startNewSession)
                }
                Button(action: model.startNewSession) {
                    Label(
                        agent == .t3 ? "Start in T3 Code" : "Open in Terminal",
                        systemImage: agent == .t3 ? "arrow.up.forward.app" : "terminal"
                    )
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(Capsule().fill(ClaudeLook.orange))
                }
                .buttonStyle(.plain)
                .disabled(
                    model.newSessionDirectory == nil
                        || (agent.needsPrompt
                            && AgentReply.normalizedPrompt(model.newSessionPrompt) == nil)
                )
            }
            .padding(.leading, 12)
            .padding(.trailing, 5)
            .padding(.vertical, 5)
            .background(Capsule().fill(.white.opacity(0.09)))
            if let error = model.newSessionError {
                Text(error)
                    .font(.system(size: 10))
                    .foregroundStyle(Color(hex: 0xF87171))
                    .lineLimit(1)
                    .padding(.leading, 12)
            }
        }
    }
}
