import AppKit

@MainActor
final class MenuController: NSObject, NSMenuDelegate {
    private let store: ConfigStore
    private let claude: ClaudeApp
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let menu = NSMenu()
    private var modeItems: [(mode: DeploymentMode, item: NSMenuItem)] = []
    private(set) var isRestarting = false

    init(store: ConfigStore, claude: ClaudeApp) {
        self.store = store
        self.claude = claude
        super.init()

        menu.autoenablesItems = false
        menu.delegate = self
        for mode in DeploymentMode.allCases {
            let item = NSMenuItem(title: mode.menuTitle, action: #selector(chooseMode), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            menu.addItem(item)
            modeItems.append((mode, item))
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate), keyEquivalent: "q")

        statusItem.button?.image = NSImage(named: "MenuBarIcon")
        statusItem.button?.setAccessibilityLabel("Claude Mode Switcher")
        statusItem.button?.toolTip = "Claude Mode Switcher"
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let current = store.currentMode()
        for (mode, item) in modeItems {
            item.state = mode == current ? .on : .off
            item.isEnabled = !isRestarting
        }
    }

    @objc private func chooseMode(_ sender: NSMenuItem) {
        guard !isRestarting,
              let mode = (sender.representedObject as? String).flatMap(DeploymentMode.init) else { return }
        do {
            try store.setMode(mode)
        } catch {
            showError("Couldn't change the mode", error.localizedDescription)
            return
        }

        let running = claude.isRunning
        let alert = NSAlert()
        alert.messageText = running ? "Restart Claude Desktop now?" : "Open Claude Desktop now?"
        alert.informativeText = running
            ? "“\(mode.menuTitle)” takes effect after a restart. Restarting interrupts anything Claude is doing."
            : "Claude Desktop will open with “\(mode.menuTitle)”."
        // The first button is the default. Don't open Claude by default if it wasn't already running.
        let yes: NSApplication.ModalResponse = running ? .alertFirstButtonReturn : .alertSecondButtonReturn
        let no: NSButton
        if running {
            alert.addButton(withTitle: "Yes")
            no = alert.addButton(withTitle: "No")
        } else {
            no = alert.addButton(withTitle: "No")
            alert.addButton(withTitle: "Yes")
        }
        guard show(alert, escapeButton: no) == yes else { return }

        isRestarting = true
        Task {
            await restart(into: mode)
            isRestarting = false
        }
    }

    private func restart(into mode: DeploymentMode) async {
        guard await claude.quit() else {
            showError("Claude Desktop didn't quit",
                      "Quit it yourself, then choose “\(mode.menuTitle)” again to open it in that mode.")
            return
        }
        do {
            // A running Claude can save its in-memory settings over ours, so set the mode again.
            try store.setMode(mode)
            try await claude.open()
        } catch {
            showError("Couldn't reopen Claude Desktop", error.localizedDescription)
        }
    }

    private func showError(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = detail
        _ = show(alert)
    }

    private func show(_ alert: NSAlert, escapeButton: NSButton? = nil) -> NSApplication.ModalResponse {
        // A button has only one key equivalent, so the default button (Return) can't also be given Escape.
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let escapeButton, event.charactersIgnoringModifiers == "\u{1b}" else { return event }
            escapeButton.performClick(nil)
            return nil
        }
        defer { monitor.map(NSEvent.removeMonitor) }

        // Without a Dock icon, the alert could otherwise open behind other windows.
        NSApp.activate()
        alert.window.level = .floating
        return alert.runModal()
    }
}

private extension DeploymentMode {
    var menuTitle: String {
        switch self {
        case .subscription: "Use Claude Subscription"
        case .thirdParty: "Use 3P Inference"
        }
    }
}
