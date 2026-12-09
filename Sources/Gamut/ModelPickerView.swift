import GamutCore
import SwiftUI

/// T3 Code's model picker: provider rail, searchable model list with ⌘1–⌘4 shortcuts and a
/// "Reasoning" column for the effort of the model under the pointer.
struct ModelPickerView: View {
    let providers: [T3ProviderChoice]
    let selection: T3Selection?
    let onPick: (T3ProviderChoice, T3ModelChoice, String?, Bool) -> Void
    let onClose: () -> Void

    @State private var query = ""
    @State private var providerID: String?
    @State private var showAll = false
    @State private var focus: String?
    @FocusState private var searching: Bool

    private var provider: T3ProviderChoice? {
        providers.first { $0.id == (providerID ?? selection?.provider) } ?? providers.first
    }

    /// The chosen provider's own color marks the selection, instead of one color for all.
    private var accent: Color { provider.map { ProviderMark.brand($0.driver) } ?? .white }

    private var matches: [T3ModelChoice] {
        let all = provider?.models ?? []
        let text = query.trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? all : all.filter { $0.label.localizedCaseInsensitiveContains(text) }
    }

    private var visible: [T3ModelChoice] {
        showAll || !query.isEmpty ? matches : Array(matches.prefix(4))
    }

    /// The model whose efforts the right column lists: hovered, else the chosen one.
    private var focused: T3ModelChoice? {
        let id = focus ?? (selection?.provider == provider?.id ? selection?.model : nil)
        return provider?.models.first { $0.id == id } ?? visible.first
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                rail
                VStack(alignment: .leading, spacing: 0) {
                    search
                    list
                }
                .frame(maxWidth: .infinity)
                Divider().overlay(.white.opacity(0.1))
                reasoning.frame(width: 150)
            }
            Divider().overlay(.white.opacity(0.1))
            footer
        }
        .frame(width: 470, height: 276)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: 0x141416)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.14)))
        .shadow(color: .black.opacity(0.5), radius: 14, y: 6)
        .foregroundStyle(.white)
        .onAppear { searching = true }
        .onExitCommand(perform: onClose)
    }

    private var rail: some View {
        VStack(spacing: 10) {
            ForEach(providers) { item in
                Button {
                    providerID = item.id
                    showAll = false
                } label: {
                    HStack(spacing: 4) {
                        ProviderMark(driver: item.driver, tint: nil, size: 16)
                        Capsule()
                            .fill(ProviderMark.brand(item.driver))
                            .frame(width: 2.5, height: 16)
                            .opacity(item.id == provider?.id ? 1 : 0)
                    }
                }
                .buttonStyle(.plain)
                .help(item.name)
                .accessibilityLabel(item.name)
            }
            Spacer()
        }
        .padding(.top, 14)
        .frame(width: 42)
        .overlay(alignment: .trailing) { Divider().overlay(.white.opacity(0.1)) }
    }

    private var search: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.45))
            TextField("Search models…", text: $query)
                .textFieldStyle(.plain)
                .focused($searching)
        }
        .font(.system(size: 12))
        .padding(.horizontal, 12)
        .frame(height: 36)
        .overlay(alignment: .bottom) {
            Rectangle().fill(accent.opacity(0.7)).frame(height: 1)
                .padding(.horizontal, 10)
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(Array(visible.enumerated()), id: \.element.id) { index, choice in
                row(choice, index: index)
            }
            if !showAll && query.isEmpty && matches.count > visible.count {
                Button("Show more") { showAll = true }
                    .buttonStyle(.plain)
                    .font(.system(size: 12))
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                    .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 6))
            }
            Spacer(minLength: 0)
        }
        .padding(8)
    }

    private func row(_ choice: T3ModelChoice, index: Int) -> some View {
        let chosen = selection?.provider == provider?.id && selection?.model == choice.id
        return Button {
            choose(choice)
        } label: {
            HStack(spacing: 8) {
                ProviderMark(driver: provider?.driver ?? "", tint: nil, size: 14)
                Text(choice.label).font(.system(size: 12))
                if chosen {
                    Image(systemName: "checkmark").font(.system(size: 10))
                        .foregroundStyle(accent)
                }
                Spacer()
                if index < 4 {
                    Text("⌘\(index + 1)")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.4))
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(accent.opacity(focused?.id == choice.id ? 0.16 : 0)))
        }
        .buttonStyle(.plain)
        .onHover { if $0 { focus = choice.id } }
        .background {
            if index < 4 {
                Button("") { choose(choice) }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                    .opacity(0).allowsHitTesting(false)
            }
        }
    }

    private func choose(_ choice: T3ModelChoice) {
        guard let provider else { return }
        let effort =
            choice.efforts.contains(selection?.effort ?? "")
            ? selection?.effort : choice.defaultEffort
        onPick(provider, choice, effort, selection?.ultracode ?? false)
        if choice.efforts.isEmpty { onClose() } else { focus = choice.id }
    }

    private var reasoning: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Reasoning").foregroundStyle(.white.opacity(0.5))
                Spacer()
                Text(focused?.label.replacingOccurrences(of: "Claude ", with: "") ?? "")
                    .foregroundStyle(.white.opacity(0.4)).lineLimit(1)
            }
            .font(.system(size: 11))
            .padding(.horizontal, 12)
            .frame(height: 36)
            .overlay(alignment: .bottom) {
                Rectangle().fill(.white.opacity(0.1)).frame(height: 1).padding(.horizontal, 10)
            }
            VStack(spacing: 1) {
                ForEach(focused?.efforts ?? [], id: \.self) { effort in
                    Button {
                        if let provider, let focused {
                            onPick(provider, focused, effort, selection?.ultracode ?? false)
                        }
                        onClose()
                    } label: {
                        HStack {
                            Text(T3Providers.effortLabel(effort)).font(.system(size: 12))
                            Spacer()
                            if isCurrent(effort) {
                                Image(systemName: "checkmark").font(.system(size: 10))
                                    .foregroundStyle(accent)
                            }
                        }
                        .padding(.horizontal, 6)
                        .frame(height: 28)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            .padding(8)
        }
    }

    /// Ultracode switches on the model being used; the access mode is T3 Code's own to change.
    private var footer: some View {
        HStack {
            let target = focused ?? visible.first
            if target?.hasUltracode == true {
                let on = selection?.ultracode ?? false
                Button {
                    if let provider, let target {
                        onPick(provider, target, selection?.effort ?? target.defaultEffort, !on)
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "point.3.connected.trianglepath.dotted")
                        Text("Ultracode")
                    }
                    .font(.system(size: 11))
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 7).fill(
                            on ? accent.opacity(0.35) : .white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(on ? 1 : 0.6))
            }
            Spacer()
            if let access = selection?.access {
                HStack(spacing: 5) {
                    Image(systemName: access == "full-access" ? "lock.open" : "lock")
                    Text(Self.accessLabel(access))
                }
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.5))
                .help("Change the access mode in T3 Code")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
    }

    static func accessLabel(_ mode: String) -> String {
        switch mode {
        case "full-access": "Full access"
        case "approval-required": "Approval required"
        case "auto-accept-edits": "Auto-accept edits"
        default: mode.capitalized
        }
    }

    private func isCurrent(_ effort: String) -> Bool {
        selection?.provider == provider?.id && selection?.model == focused?.id
            && selection?.effort == effort
    }
}
