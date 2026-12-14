import AppKit
import ApplicationServices
import GamutCore
import OSLog
import SwiftUI

let log = Logger(subsystem: "dev.gamut", category: "app")

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// One island per allowed display; they share the model and only the active one reacts.
    private var panels: [CGDirectDisplayID: (panel: NotchPanel, geometry: NotchGeometry)] = [:]
    private var panel: NotchPanel? { model.flatMap { panels[$0.activeDisplay]?.panel } }
    private var model: NotchModel?
    private var nowPlaying: NowPlayingMonitor?
    private var waveform: AudioWaveformMonitor?
    private var agents: AgentMonitor?
    private var chats: ClaudeChatMonitor?
    private var t3: T3Monitor?
    private var dictation: DictationMonitor?
    private var localDictation: DictationController?
    private var usage: SubscriptionUsageMonitor?
    private var transcripts: TranscriptMonitor?
    private var boss: BossMonitor?
    private var home: HomeMonitor?
    private var clipboard: ClipboardMonitor?
    private var musicBrowser: MusicBrowser?
    private var notesStore: NotesStore?
    private var updates: UpdateController?
    private var launcher: SessionLauncher?
    private var replies: ReplySender?
    private var settingsWindow: NSWindow?
    private var dismissal = HoverDismissal()
    private var dwell = HoverDwell()
    private var shortcuts: ShortcutMonitor?
    private var hoverTimer: Timer?
    private var hoverRate: PointerPollRate?
    private var scrollMonitor: Any?
    private var notchHoverMonitor: Any?
    private var notchDwell: Timer?
    private var swipe = SwipeDetector()

    private func configureHooks(for model: NotchModel) {
        let path = Bundle.main.executableURL?.resolvingSymlinksInPath().path
        for provider in AgentProvider.hooked {
            let url = provider.hooksURL
            if HookInstaller.isInstalled(settingsURL: url, provider: provider) {
                model.installedHooks.insert(provider)
            }
            if let path,
                HookInstaller.needsUpdate(
                    settingsURL: url, executablePath: path, provider: provider)
            {
                do {
                    try HookInstaller.install(
                        executablePath: path, settingsURL: url, provider: provider)
                } catch {
                    log.error("updating \(provider.name) hooks failed: \(error)")
                }
            }
        }
        model.onInstallHooks = { [weak model] provider in
            guard let path else { return }
            do {
                try HookInstaller.install(
                    executablePath: path, settingsURL: provider.hooksURL, provider: provider)
                model?.installedHooks.insert(provider)
            } catch {
                log.error("installing \(provider.name) hooks failed: \(error)")
                NSAlert(error: error).runModal()
            }
        }
        model.onRemoveHooks = { [weak model] provider in
            do {
                try HookInstaller.uninstall(settingsURL: provider.hooksURL, provider: provider)
                model?.installedHooks.remove(provider)
            } catch {
                log.error("removing \(provider.name) hooks failed: \(error)")
                NSAlert(error: error).runModal()
            }
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        CrashLog.install()
        BackgroundCursor.enable()
        Self.migrateSettingsFromSpectrum()
        let settings = GamutSettings.load(from: .standard)
        guard let geometry = currentGeometry(displays: settings.islandDisplays) else {
            log.error("no screen available")
            return
        }
        let model = NotchModel(geometry: geometry, settings: settings)
        model.activeDisplay = islandDisplay ?? 0
        configureHooks(for: model)
        enableLaunchAtLoginOnce(for: model)
        model.onOpenSettings = { [weak self] in self?.showSettings() }
        model.onOpenChat = { _ in
            NSRunningApplication.runningApplications(
                withBundleIdentifier: "com.anthropic.claudefordesktop"
            ).first?.activate()
        }

        // Felt only on Force Touch trackpads, and only while a finger is on them.
        model.onHaptic = { cue in
            let pattern: NSHapticFeedbackManager.FeedbackPattern =
                switch cue {
                case .expand: .levelChange
                case .collapse: .alignment
                }
            NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
        }

        let nowPlaying = NowPlayingMonitor(model: model)
        let waveform = AudioWaveformMonitor(model: model)
        model.onWaveformActivity = { [weak waveform] active in waveform?.setActive(active) }
        model.onCommand = { [weak nowPlaying] in nowPlaying?.send($0) }
        musicBrowser = MusicBrowser(model: model)
        notesStore = NotesStore(model: model)
        model.onPlaybackSettingsChange = { [weak nowPlaying] in nowPlaying?.settingsChanged() }
        nowPlaying.start()

        let agents = AgentMonitor(model: model)
        model.onPermission = { [weak agents] sessionID, requestID, decision in
            agents?.answer(sessionID: sessionID, requestID: requestID, with: decision)
        }
        model.onReleasePermissionRequests = { [weak agents] in agents?.releasePermissions() }
        agents.start()
        let chats = ClaudeChatMonitor(model: model)
        model.onChatReply = { [weak chats] text, id in chats?.reply(text, to: id) }
        chats.start()
        let t3 = T3Monitor(model: model)
        model.onOpenLink = { [weak t3] in t3?.open($0) }
        t3.start()
        model.t3Control = T3Controller(model: model)
        let dictation = DictationMonitor(model: model)
        dictation.start()
        self.dictation = dictation
        let localDictation = DictationController(model: model)
        localDictation.start()
        self.localDictation = localDictation
        model.dictationControl = localDictation
        let transcripts = TranscriptMonitor(model: model)
        let boss = BossMonitor(model: model)
        let usage = SubscriptionUsageMonitor(model: model)
        model.onTranscriptHook = { [weak transcripts, weak boss] id in
            transcripts?.receivedHook(for: id)
            boss?.update()
        }
        let home = HomeMonitor(model: model)
        let clipboard = ClipboardMonitor(model: model)
        model.onPasteClip = { [weak clipboard] in clipboard?.paste($0) }
        model.onClipboardSettingChange = { [weak clipboard] in clipboard?.update() }
        clipboard.update()
        let updates = UpdateController(model: model)
        model.onCheckForUpdates = { [weak updates] in updates?.check(manual: true) }
        updates.start()
        let launcher = SessionLauncher(model: model)
        model.onChooseFiles = { [weak launcher] in launcher?.chooseFiles() }
        model.onStartSession = { [weak launcher, weak t3] agent, directory, prompt in
            if agent == .t3 {
                t3?.startThread(in: directory, prompt: prompt ?? "")
            } else {
                launcher?.start(agent, in: directory, prompt: prompt)
            }
        }
        model.onChooseFolder = { [weak launcher] in launcher?.chooseFolder() }
        model.onOpenTerminal = { [weak launcher] tab in launcher?.focus(tab) }
        let replies = ReplySender(model: model)
        model.onReply = { [weak replies, weak t3] prompt, session in
            if session.provider == .t3 {
                t3?.send(prompt, to: session)
            } else {
                replies?.send(prompt, to: session)
            }
        }

        let shortcuts = ShortcutMonitor(
            modifier: { [weak model] in model?.settings.shortcut ?? .doubleCommand },
            custom: { [weak model] in
                model?.capturingDictationKey == true ? nil : model?.settings.customShortcut
            },
            onDoubleTap: { [weak self] in self?.toggleAgentsPanel() },
            onEscape: { [weak model] in model?.agentsOpen = false },
            onLocalKey: { [weak self] event in self?.handlePanelKey(event) ?? false },
            onClick: { [weak model] location in
                guard let model, model.agentsOpen else { return }
                let visible = NotchLayout.visibleRect(
                    for: .agents, geometry: model.geometry, agentsBody: model.agentsBody)
                if !visible.contains(location) { model.agentsOpen = false }
            }
        )
        shortcuts.start()
        requestAccessibilityIfNeeded()
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) {
            [weak self] event in
            MainActor.assumeIsolated { self?.handleScroll(event) }
            return event
        }

        // A hidden island polls nothing, so the notch itself is watched by events: moving the
        // pointer onto it opens the panel, with or without agents running.
        notchHoverMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) {
            [weak self] _ in
            MainActor.assumeIsolated {
                self?.followPointerToDisplay()
                self?.pointerMovedWhileHidden()
            }
        }
        model.onDisplaysChange = { [weak self] in self?.relocate() }

        model.onModeChange = { [weak self] mode in
            if mode != .agents, mode != .permission, self?.panel?.isKeyWindow == true {
                self?.panel?.resignKey()
                // Typing in the panel made Gamut frontmost; hand focus back to the user's app.
                if NSApp.isActive, self?.settingsWindow?.isVisible != true { NSApp.deactivate() }
            }
            self?.updatePointerTracking(for: mode, at: NSEvent.mouseLocation)
        }
        // Panel-only monitors sleep while it is closed instead of ticking to check.
        model.onPanelChange = {
            [weak chats, weak transcripts, weak boss, weak t3, weak usage, weak home] in
            home?.update()
            chats?.tick()
            t3?.update()
            transcripts?.update()
            boss?.update()
            usage?.update()
        }

        self.model = model
        syncPanels()
        self.nowPlaying = nowPlaying
        self.waveform = waveform
        self.agents = agents
        self.chats = chats
        self.t3 = t3
        self.transcripts = transcripts
        self.boss = boss
        self.usage = usage
        self.home = home
        self.clipboard = clipboard
        self.updates = updates
        usage.update()
        self.launcher = launcher
        self.replies = replies
        self.shortcuts = shortcuts
    }

    func applicationWillTerminate(_ notification: Notification) {
        waveform?.setActive(false)
        agents?.stop()
        localDictation?.engine.stop()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        relocate()
    }

    /// Makes the active display the one the pointer is on, and gives every allowed display its
    /// island.
    private func relocate(force: Bool = true) {
        guard let model, let geometry = currentGeometry(displays: model.settings.islandDisplays)
        else { return }
        let moved = model.activeDisplay != islandDisplay
        guard force || moved else { return }
        model.activeDisplay = islandDisplay ?? 0
        if geometry != model.geometry { model.geometry = geometry }
        syncPanels()
        updatePointerTracking(for: model.mode, at: NSEvent.mouseLocation)
    }

    /// One panel per allowed display, placed from that display's own notch; the others go away.
    private func syncPanels() {
        guard let model else { return }
        let screens = NSScreen.screens
        let allowed = model.settings.islandDisplays.allowed(
            isBuiltIn: screens.map { CGDisplayIsBuiltin($0.displayID) != 0 }
        ).map { screens[$0] }
        let ids = Set(allowed.map(\.displayID))
        for id in panels.keys where !ids.contains(id) {
            panels.removeValue(forKey: id)?.panel.orderOut(nil)
        }
        for screen in allowed {
            let id = screen.displayID
            let geometry = Self.geometry(of: screen)
            if let existing = panels[id], existing.geometry == geometry { continue }
            let panel = panels[id]?.panel ?? NotchPanel(frame: .zero)
            panel.contentView = NSHostingView(
                // The panel never activates the app, and glass goes flat in an inactive window.
                rootView: NotchRootView(model: model, display: id, displayGeometry: geometry)
                    .environment(\.controlActiveState, .key))
            panel.setFrame(NotchLayout.panelFrame(for: geometry), display: true)
            panel.orderFrontRegardless()
            panels[id] = (panel, geometry)
        }
        // Only the island being used takes clicks (see `tick`).
        for (id, entry) in panels where id != model.activeDisplay {
            entry.panel.ignoresMouseEvents = true
        }
    }

    /// With more than one display allowed, the island being used follows the pointer, unless
    /// it is open: then the pointer leaving closes it first.
    private func followPointerToDisplay() {
        guard let model, model.mode != .agents, model.mode != .permission,
            !islandFrame.contains(NSEvent.mouseLocation)
        else { return }
        relocate(force: false)
    }

    /// The display being used, to tell when the pointer has left it.
    private var islandDisplay: CGDirectDisplayID?
    private var islandFrame = CGRect.null

    private static func geometry(of screen: NSScreen) -> NotchGeometry {
        NotchGeometry(
            screenFrame: screen.frame, topLeftArea: screen.auxiliaryTopLeftArea,
            topRightArea: screen.auxiliaryTopRightArea, visibleTop: screen.visibleFrame.maxY)
    }

    private func currentGeometry(displays: IslandDisplays) -> NotchGeometry? {
        let screens = NSScreen.screens
        let pointer = NSEvent.mouseLocation
        guard
            let index = displays.screen(
                isBuiltIn: screens.map { CGDisplayIsBuiltin($0.displayID) != 0 },
                pointer: screens.firstIndex { NSMouseInRect(pointer, $0.frame, false) },
                current: screens.firstIndex { $0.displayID == islandDisplay })
        else { return nil }
        let screen = screens[index]
        islandDisplay = screen.displayID
        islandFrame = screen.frame
        return Self.geometry(of: screen)
    }

    private func toggleAgentsPanel() {
        guard let model else { return }
        model.agentsOpen.toggle()
        if model.agentsOpen { panel?.makeKey() }
    }

    private func handlePanelKey(_ event: NSEvent) -> Bool {
        // ⌘V with a copied file or image attaches it to the open T3 reply instead of pasting.
        if let panel, panel.isKeyWindow, event.window === panel, let model,
            event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command,
            event.charactersIgnoringModifiers == "v", model.t3Connected,
            model.selectedSession?.provider == .t3
        {
            let pasted = ComposerAttachment.fromPasteboard()
            if !pasted.isEmpty {
                model.composerAttachments.append(contentsOf: pasted)
                return true
            }
        }
        guard let panel, panel.isKeyWindow, event.window === panel,
            event.modifierFlags.intersection([.command, .shift, .option, .control]).isEmpty,
            let key = PanelKey(rawValue: event.keyCode)
        else { return false }
        return model?.handlePanelKey(key, repeating: event.isARepeat) ?? false
    }

    /// While the island is hidden there is nothing to hover, so the pointer poll stops entirely
    /// and Gamut stays asleep until music or the shortcut wakes it.
    private func updatePointerTracking(for mode: NotchMode, at pointer: CGPoint) {
        if mode == .hidden {
            hoverTimer?.invalidate()
            hoverTimer = nil
            hoverRate = nil
            tick(at: pointer)
            return
        }
        guard let model else { return }
        let rect = NotchLayout.visibleRect(
            for: mode, geometry: model.geometry, lyrics: model.lyrics != nil,
            statusEar: model.statusEarWidth, statusPill: model.statusPillWidth,
            compactExtra: model.compactExtraWidth, compactPill: model.compactPillWidth,
            dictationRows: model.dictationRows, agentsBody: model.agentsBody)
        let rate = PointerPollRate.resolve(pointer: pointer, island: rect, previous: hoverRate)
        guard hoverRate != rate else { return }
        hoverTimer?.invalidate()
        let timer = Timer.scheduledTimer(withTimeInterval: rate.interval, repeats: true) {
            [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let pointer = NSEvent.mouseLocation
                self.tick(at: pointer)
                if let mode = self.model?.mode, mode != .hidden {
                    self.updatePointerTracking(for: mode, at: pointer)
                }
            }
        }
        timer.tolerance = rate.tolerance
        hoverTimer = timer
        hoverRate = rate
    }

    /// The notch plus some slack below and to the sides: with another display above, the pointer
    /// crosses the notch quickly instead of resting on its top edge.
    private func notchTarget(_ geometry: NotchGeometry) -> CGRect {
        let notch = geometry.notch
        return CGRect(
            x: notch.minX - 14, y: notch.minY - 16, width: notch.width + 28,
            height: notch.height + 16)
    }

    private func pointerMovedWhileHidden() {
        guard let model, model.mode == .hidden, model.settings.openAgentsOnHover,
            !model.settings.privacyMode, notchDwell == nil,
            notchTarget(model.geometry).contains(NSEvent.mouseLocation)
        else { return }
        notchDwell = Timer.scheduledTimer(withTimeInterval: HoverDwell.delay, repeats: false) {
            [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let model = self.model else { return }
                self.notchDwell = nil
                if model.mode == .hidden,
                    self.notchTarget(model.geometry).contains(NSEvent.mouseLocation)
                {
                    model.agentsOpen = true
                }
            }
        }
    }

    /// Polls the pointer instead of using tracking areas: the panel ignores mouse events while
    /// compact so clicks reach the menu bar underneath.
    private func tick(at pointer: CGPoint) {
        guard let model, let panel else { return }
        let rect = NotchLayout.visibleRect(
            for: model.mode, geometry: model.geometry, lyrics: model.lyrics != nil,
            statusEar: model.statusEarWidth, statusPill: model.statusPillWidth,
            compactExtra: model.compactExtraWidth, compactPill: model.compactPillWidth,
            dictationRows: model.dictationRows, agentsBody: model.agentsBody)
        let hovering = rect.insetBy(dx: -2, dy: -2).contains(pointer)
        let agentsOnHover = model.settings.openAgentsOnHover && !model.settings.privacyMode
        // With music playing the island splits in three: the left ear opens the panel on the
        // music tab, the right ear on the agents and the notch between them on Home. A resting
        // island opens the agents from anywhere. Without open-on-hover the left ear still shows
        // the mini player.
        let split = model.mode == .compact && agentsOnHover
        let splitTab: AgentsTab
        if model.geometry.hasHardwareNotch {
            let notch = model.geometry.notch
            splitTab =
                pointer.x < notch.minX ? .playing : pointer.x > notch.maxX ? .sessions : .home
        } else if model.showCompactAgents {
            splitTab = pointer.x < rect.midX ? .playing : .sessions
        } else {
            splitTab = .playing
        }
        let playerHover = hovering && !split
        if model.isHovering != playerHover { model.isHovering = playerHover }
        // A half-typed reply keeps the panel open even if the pointer drifts away.
        let open = model.mode == .agents && model.replyDraft.isEmpty && model.chatReplyDraft.isEmpty
        if dismissal.update(isOpen: open, isInside: hovering) {
            model.agentsOpen = false
        }
        let dwelled = dwell.update(
            isInside: hovering && (model.mode == .status || split), now: Date())
        if dwelled, agentsOnHover {
            if split { model.tab = splitTab }
            model.agentsOpen = true
        }
        let interactive = model.mode.capturesClicks(pointerOverIsland: hovering)
        if panel.ignoresMouseEvents == interactive { panel.ignoresMouseEvents = !interactive }
    }

    /// The rename changed the bundle id, which started a new preferences domain: bring the old
    /// settings (and the Cider token in them) along once.
    private static func migrateSettingsFromSpectrum() {
        let defaults = UserDefaults.standard
        guard defaults.data(forKey: "settings") == nil,
            let old = UserDefaults(suiteName: "dev.asykixd.spectrum")?.data(forKey: "settings")
        else { return }
        defaults.set(old, forKey: "settings")
    }

    /// An always-present island should survive a reboot, so the first launch turns it on. After
    /// that the Settings toggle decides: switching it off is never undone.
    private func enableLaunchAtLoginOnce(for model: NotchModel) {
        let key = "launchAtLoginOffered"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        model.refreshLaunchAtLogin()
        guard model.launchAtLogin != .unavailable else { return }
        UserDefaults.standard.set(true, forKey: key)
        model.setLaunchAtLogin(true)
    }

    private func showSettings() {
        guard let model else { return }
        model.agentsOpen = false
        model.refreshLaunchAtLogin()
        if settingsWindow == nil {
            let window = SettingsView.makeWindow(model: model)
            let available = NSScreen.main?.visibleFrame.height ?? 850
            window.setContentSize(NSSize(width: 780, height: min(600, available - 60)))
            window.center()
            settingsWindow = window
        }
        // An accessory app has to activate itself for its window to take keyboard focus.
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    /// Two-finger swipe across the expanded player changes the track, like flicking a card.
    private func handleScroll(_ event: NSEvent) {
        guard let model, model.mode == .expanded, event.momentumPhase.isEmpty else { return }
        let phase: SwipeDetector.Phase
        if event.phase.contains(.began) {
            phase = .began
        } else if event.phase.contains(.ended) || event.phase.contains(.cancelled) {
            phase = .ended
        } else if event.phase.contains(.changed) {
            phase = .changed
        } else {
            return
        }
        // With natural scrolling the deltas follow the content, not the fingers.
        let sign = event.isDirectionInvertedFromDevice ? 1.0 : -1.0
        let direction = swipe.handle(
            deltaX: sign * event.scrollingDeltaX, deltaY: event.scrollingDeltaY, phase: phase)
        switch direction {
        case .left: model.perform(.nextTrack)
        case .right: model.perform(.previousTrack)
        case nil: break
        }
    }

    /// Global ⌘ and Esc monitoring needs Accessibility; macOS shows its own prompt once.
    private func requestAccessibilityIfNeeded() {
        let key = "AXTrustedCheckOptionPrompt" as CFString
        if !AXIsProcessTrustedWithOptions([key: true] as CFDictionary) {
            log.notice("waiting for Accessibility permission for the ⌘⌘ shortcut")
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
    }
}
