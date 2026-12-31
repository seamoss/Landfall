import AppKit
import LandfallCore

/// NSMenuItem that runs a closure, with an optional SF Symbol and shortcut.
final class ActionItem: NSMenuItem {
    private var handler: (() -> Void)?

    init(_ title: String, symbol: String? = nil, key: String = "", _ handler: (() -> Void)? = nil) {
        super.init(title: title, action: handler == nil ? nil : #selector(fire), keyEquivalent: key)
        self.handler = handler
        target = self
        if let symbol { image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
    }

    required init(coder: NSCoder) { fatalError() }

    @objc func fire() { handler?() }

    /// Second line under the title (macOS 14.4+).
    func detail(_ text: String?) -> Self {
        if #available(macOS 14.4, *), let text { subtitle = text }
        return self
    }
}

/// The menu bar timeline: what landed, where it went, what needs a decision.
final class MenuBarController: NSObject, NSMenuDelegate {
    let engine: Engine
    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

    init(engine: Engine) {
        self.engine = engine
        super.init()
        statusItem.button?.image = Self.glyph
        statusItem.button?.imagePosition = .imageLeading
        statusItem.button?.setAccessibilityTitle("Landfall")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        engine.onChange = { [weak self] in self?.refreshBadge() }
        Updater.shared.onChange = { [weak self] in self?.refreshBadge() }
        Activity.shared.onChange = { [weak self] in self?.activityChanged() }
        Activity.shared.onLanded = { [weak self] in self?.landed() }
        refreshBadge()
    }

    /// The app icon's idea in a template glyph: an arrow touching down on a shoreline. `arrowDY` moves
    /// the arrow (down is positive) and `arrowAlpha` fades it; the shoreline never moves.
    static func glyph(arrowDY: CGFloat = 0, arrowAlpha: CGFloat = 1) -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.withAlphaComponent(arrowAlpha).set()
            let arrow = NSBezierPath()
            arrow.move(to: NSPoint(x: 7.6, y: 1.5 + arrowDY))
            arrow.line(to: NSPoint(x: 10.4, y: 1.5 + arrowDY))
            arrow.line(to: NSPoint(x: 10.4, y: 7.5 + arrowDY))
            arrow.line(to: NSPoint(x: 13.6, y: 7.5 + arrowDY))
            arrow.line(to: NSPoint(x: 9, y: 13 + arrowDY))
            arrow.line(to: NSPoint(x: 4.4, y: 7.5 + arrowDY))
            arrow.line(to: NSPoint(x: 7.6, y: 7.5 + arrowDY))
            arrow.close()
            arrow.lineJoinStyle = .round
            arrow.lineWidth = 1
            arrow.fill()
            arrow.stroke()
            NSColor.black.set()
            let shore = NSBezierPath()
            shore.move(to: NSPoint(x: 1.5, y: 16.2))
            shore.curve(to: NSPoint(x: 16.5, y: 16.2), controlPoint1: NSPoint(x: 6, y: 13.4), controlPoint2: NSPoint(x: 12, y: 13.4))
            shore.lineWidth = 1.6
            shore.lineCapStyle = .round
            shore.stroke()
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "Landfall"
        return img
    }

    static let glyph: NSImage = glyph()

    // MARK: Animation

    /// Working: the arrow bobs gently above the shore (1.2 s per bob, 20 fps).
    static let bobFrames: [NSImage] = (0..<24).map { i in
        glyph(arrowDY: -2.4 * (0.5 - 0.5 * cos(2 * .pi * CGFloat(i) / 24)))
    }
    /// Landed: the arrow drops in from above, touches down a little past the shore, and settles (0.4 s).
    static let dropFrames: [NSImage] = [-6, -4.5, -3, -1.5, 0, 1.2, 1.6, 1.0, 0.4, 0].map { glyph(arrowDY: $0) }
    /// Working, with Reduce Motion on: no movement, just a faded arrow.
    static let busyStill = glyph(arrowAlpha: 0.45)

    private var busyTimer: Timer?
    private var busyStart: DispatchWorkItem?
    private var landingTimer: Timer?
    private var lastLanding = Date.distantPast
    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    private var busy: Bool { busyTimer != nil || statusItem.button?.image === Self.busyStill }

    /// Long work only shows after a second, so quick jobs never flicker the menu bar.
    private func activityChanged() {
        if let current = Activity.shared.current {
            statusItem.button?.toolTip = current.label + "…"
            guard !busy, busyStart == nil else { return }
            let start = DispatchWorkItem { [weak self] in
                self?.busyStart = nil
                guard Activity.shared.current != nil else { return }
                self?.startBusy()
            }
            busyStart = start
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: start)
        } else {
            statusItem.button?.toolTip = nil
            busyStart?.cancel()
            busyStart = nil
            stopBusy()
        }
    }

    private func startBusy() {
        stopLanding()
        guard !reduceMotion else {
            statusItem.button?.image = Self.busyStill
            return
        }
        var frame = 0
        busyTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20, repeats: true) { [weak self] _ in
            frame = (frame + 1) % Self.bobFrames.count
            self?.statusItem.button?.image = Self.bobFrames[frame]
        }
        RunLoop.main.add(busyTimer!, forMode: .common)  // keep moving while the menu is open
    }

    private func stopBusy() {
        busyTimer?.invalidate()
        busyTimer = nil
        if landingTimer == nil { statusItem.button?.image = Self.glyph }
    }

    /// One touch-down per burst: a batch of filings plays it once.
    private func landed() {
        guard !reduceMotion, !busy, landingTimer == nil, Date().timeIntervalSince(lastLanding) > 1.5 else { return }
        lastLanding = Date()
        var frame = 0
        landingTimer = Timer.scheduledTimer(withTimeInterval: 0.4 / Double(Self.dropFrames.count), repeats: true) { [weak self] t in
            guard let self else { return t.invalidate() }
            guard frame < Self.dropFrames.count else { return self.stopLanding() }
            self.statusItem.button?.image = Self.dropFrames[frame]
            frame += 1
        }
        RunLoop.main.add(landingTimer!, forMode: .common)
    }

    private func stopLanding() {
        landingTimer?.invalidate()
        landingTimer = nil
        if busyTimer == nil, statusItem.button?.image !== Self.busyStill { statusItem.button?.image = Self.glyph }
    }

    func refreshBadge() {
        let n = engine.ledger.count(status: "proposed")
        statusItem.button?.title = n > 0 ? "\(n)" : ""
        statusItem.button?.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        statusItem.button?.setAccessibilityValue(n > 0 ? "\(n) waiting for a decision" : nil)
    }

    /// The menu as text, for `landfall menu`.
    static func outline(_ menu: NSMenu, indent: String = "") -> String {
        menu.items.map { i in
            if i.isSeparatorItem { return indent + "—" }
            var line = indent + (i.state == .on ? "✓ " : "") + i.title
            if #available(macOS 14.4, *), let d = i.subtitle { line += "  [\(d)]" }
            if let b = i.badge?.stringValue { line += "  (\(b))" }
            if !i.keyEquivalent.isEmpty { line += "  ⌘" + i.keyEquivalent.uppercased() }
            return line + (i.submenu.map { "\n" + outline($0, indent: indent + "    ") } ?? "")
        }.joined(separator: "\n")
    }

    static let decisionsShown = 5, recentShown = 5

    /// What landed and what needs you come first; everyday commands next; occasional tools are under More.
    /// Only files have icons, so they stand apart from commands.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let e = engine

        if let t = Activity.shared.current {
            let secs = Int(Date().timeIntervalSince(t.started))
            let more = Activity.shared.tasks.count - 1
            menu.addItem(ActionItem(t.label + "…", symbol: "hourglass")
                .detail((secs < 60 ? "\(secs)s" : "\(secs / 60) min") + (more > 0 ? " · and \(more) more" : "")))
            menu.addItem(.separator())
        }

        // Needs a decision
        let review = e.ledger.items(statuses: ["proposed"]).filter { fileExists($0.path) }
        if !review.isEmpty {
            menu.addItem(.sectionHeader(title: "Needs a Decision"))
            for it in review.prefix(Self.decisionsShown) { menu.addItem(reviewItem(it)) }
            let rest = review.dropFirst(Self.decisionsShown)
            if !rest.isEmpty { menu.addItem(submenu("\(rest.count) More", rest.prefix(40).map(reviewItem))) }
            let all = ActionItem("Apply All") { [weak self] in self?.applyAll(review) }
            all.badge = NSMenuItemBadge(count: review.count)
            menu.addItem(all)
            menu.addItem(.separator())
        }

        // Recently landed (what's waiting is already listed above)
        let week = e.ledger.recent(since: Date().addingTimeInterval(-7 * 86400), hideCleared: true)
        let landed = week.filter { $0.status != "proposed" || !fileExists($0.path) }
        menu.addItem(.sectionHeader(title: landed.isEmpty ? "Nothing New This Week" : "Recently Landed"))
        for it in landed.prefix(Self.recentShown) { menu.addItem(recentItem(it)) }
        let settled = week.filter { Ledger.settledStatuses.contains($0.status) }.count
        var clear: ActionItem?
        if settled > 0 {
            clear = ActionItem("Clear Filed") { [weak self] in
                e.ledger.clearSettledFromRecent()
                self?.refreshBadge()
            }
            clear?.toolTip = "Hides what's been dealt with. History, search and Undo keep working."
            clear?.badge = NSMenuItemBadge(count: settled)
        }
        let older = landed.dropFirst(Self.recentShown)
        if !older.isEmpty {
            menu.addItem(submenu("Show More", older.prefix(20).map(recentItem) + (clear.map { [.separator(), $0] } ?? [])))
            clear = nil
        }

        // Everyday commands
        menu.addItem(.separator())
        menu.addItem(ActionItem("Organize Desktop…") { OrganizerWindowController.show(engine: e) })
        menu.addItem(ActionItem("Ask Landfall…", key: "k") { AskWindowController.show(engine: e) })
        if let last = e.ledger.lastAppliedOverall() {
            let name = e.ledger.item(last.itemId)?.name
            let undo = ActionItem(name.map { "Undo “\(Self.short($0, 28))”" } ?? "Undo Last Action", key: "z") { [weak self] in
                do { _ = try e.undo(last.itemId) } catch {
                    Log.error("undo failed — \(error.localizedDescription)")
                    notify("Landfall · Couldn't undo", error.localizedDescription)
                }
                self?.refreshBadge()
            }
            undo.toolTip = name
            menu.addItem(undo)
        }
        menu.addItem(submenu("More", moreItems(clear: clear)))

        // App
        menu.addItem(.separator())
        menu.addItem(modeItem())
        if Updater.shared.isRunning, let v = Updater.shared.availableVersion {
            let up = ActionItem("Update to \(v)…") { Updater.shared.checkForUpdates() }
            up.badge = NSMenuItemBadge(string: "New")
            menu.addItem(up)
        }
        menu.addItem(ActionItem("Settings…", key: ",") { Agent.shared?.openSettings() })
        menu.addItem(ActionItem("Quit Landfall", key: "q") { NSApp.terminate(nil) })
    }

    /// Occasional tools. `clear` is here only when there's no Show More list to hold it.
    private func moreItems(clear: ActionItem?) -> [NSMenuItem] {
        let e = engine
        var items: [NSMenuItem] = [ActionItem("Scan Now", key: "r") { e.scanNow() }]
        let held = e.ledger.items(statuses: ["held"]).filter { fileExists($0.path) && $0.decision?.rule == "fallback" }
        if !held.isEmpty && Keychain.apiKey() != nil {
            let ask = ActionItem("Smart File Unplaced Items") {
                for it in held { Task { @MainActor in _ = try? await e.askAI(it.id) } }
            }
            ask.badge = NSMenuItemBadge(count: held.count)
            items.append(ask)
        }
        let keptCount = e.ledger.items(statuses: ["kept"]).count
        if keptCount > 0 {
            let rk = ActionItem("Review Kept Items") { [weak self] in
                e.reconcile()
                let found = e.reviewKept().filter { $0.status == "proposed" }.count
                notify("Landfall · Kept items", found == 0 ? "Nothing you kept has a better home yet."
                       : "\(found) kept item\(found == 1 ? " has" : "s have") a suggested home — they're waiting in the menu.")
                self?.refreshBadge()
            }
            rk.badge = NSMenuItemBadge(count: keptCount)
            items.append(rk)
        }
        let secrets = e.ledger.items(statuses: ["proposed", "held", "filed", "kept"])
            .filter { $0.decision?.rule == "credential" && fileExists($0.path) }
        if !secrets.isEmpty && Capabilities.onePasswordCLI {
            let vault = ActionItem("Import Credentials to 1Password…") { importSecrets(secrets, engine: e) }
            vault.badge = NSMenuItemBadge(count: secrets.count)
            items.append(vault)
        }
        let space = ActionItem("Space Report") { Agent.shared?.weeklySpaceReport(force: true) }
        if case .measuring(let started) = Agent.shared?.space.phase {
            _ = space.detail("Measuring… (\(max(1, Int(Date().timeIntervalSince(started) / 60))) min)")
        }
        items.append(space)
        if let clear { items.append(clear) }
        return items + [.separator(), ActionItem("Open Log") { NSWorkspace.shared.open(Paths.logURL) }]
    }

    /// Says what Landfall is doing; its submenu changes it.
    private func modeItem() -> NSMenuItem {
        let current = engine.config.mode
        let title: String
        switch current {
        case .shadow: title = "Watching Only"
        case .review: title = "Suggesting — You Approve"
        case .auto: title = "Filing Automatically"
        }
        let choices: [(Mode, String)] = [(.shadow, "Watch Only"), (.review, "Suggest — I Approve"), (.auto, "File Automatically")]
        return submenu(title, choices.map { m, name in
            let mi = ActionItem(name) { [weak self] in
                try? Config.set("mode", m.rawValue)
                if let c = try? Config.load() { self?.engine.reload(c) }
            }
            mi.state = current == m ? .on : .off
            return mi
        })
    }

    private func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let mi = ActionItem(title)
        let sub = NSMenu()
        items.forEach(sub.addItem)
        mi.submenu = sub
        return mi
    }

    private func applyAll(_ review: [Item]) {
        let failures = review.compactMap { it -> String? in
            do { _ = try engine.apply(it.id); return nil } catch { return "\(it.name): \(error.localizedDescription)" }
        }
        if !failures.isEmpty {
            failures.forEach { Log.error("apply failed — \($0)") }
            notify("Landfall · Couldn't file \(failures.count) item\(failures.count == 1 ? "" : "s")", failures.joined(separator: "\n"))
        }
        refreshBadge()
    }

    // MARK: - Rows

    static func fileIcon(_ path: String) -> NSImage {
        let icon = NSWorkspace.shared.icon(forFile: path)
        icon.size = NSSize(width: 16, height: 16)
        return icon
    }

    static func place(_ path: String) -> String {
        let dir = (path as NSString).deletingLastPathComponent
        let home = Paths.home + "/"
        return (dir.hasPrefix(home) ? String(dir.dropFirst(home.count)) : dir).split(separator: "/").joined(separator: " › ")
    }

    /// `place` without the leading Documents: most things are filed there.
    static func shortPlace(_ path: String) -> String {
        let p = place(path)
        return p.hasPrefix("Documents › ") ? String(p.dropFirst("Documents › ".count)) : p
    }

    /// Cut in the middle, so one long name doesn't widen the whole menu.
    static func short(_ name: String, _ limit: Int = 42) -> String {
        guard name.count > limit else { return name }
        let tail = limit / 3
        return name.prefix(limit - tail - 1) + "…" + name.suffix(tail)
    }

    func recentItem(_ it: Item) -> NSMenuItem {
        let status: String
        switch it.status {
        case "filed": status = Self.shortPlace(it.path)
        case "trashed": status = "Trash"
        case "held": status = "Left in \(Self.shortPlace(it.path))"
        case "kept": status = "Kept in \(Self.shortPlace(it.path))"
        case "elsewhere": status = "You moved it to \(Self.shortPlace(it.path))"
        default: status = it.status.capitalized
        }
        let sensitive = it.decision?.flags.contains("sensitive") == true ? " · Private" : ""
        let mi = ActionItem(Self.short(it.name)).detail("\(Self.short(status)) · \(ago(it.firstSeen))\(sensitive)")
        mi.image = fileExists(it.path) ? Self.fileIcon(it.path)
            : NSImage(systemSymbolName: it.status == "trashed" ? "trash" : "questionmark.folder", accessibilityDescription: nil)
        mi.toolTip = [it.name, it.decision?.reason].compactMap { $0 }.joined(separator: "\n")
        let sub = NSMenu()
        let url = URL(fileURLWithPath: it.path)
        if fileExists(it.path) {
            sub.addItem(ActionItem("Open") { NSWorkspace.shared.open(url) })
            sub.addItem(ActionItem("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) })
            if ["held", "kept", "filed", "elsewhere", "proposed"].contains(it.status) { sub.addItem(fileToMenu(it)) }
        }
        if engine.ledger.lastApplied(it.id) != nil {
            sub.addItem(ActionItem("Undo") { [weak self] in _ = try? self?.engine.undo(it.id) })
        }
        if sub.items.isEmpty { sub.addItem(ActionItem(Paths.pretty(it.path))) }
        mi.submenu = sub
        return mi
    }

    /// "File To ▸" your most-used folders lately, or one you choose.
    func fileToMenu(_ it: Item) -> NSMenuItem {
        let mi = ActionItem("File To")
        let sub = NSMenu()
        let here = (it.path as NSString).deletingLastPathComponent
        let recent = engine.ledger.recentFolders(since: Date().addingTimeInterval(-60 * 86400), limit: 8)
            .filter { $0 != here && fileExists($0) && engine.config.neverTouchFolder(containing: $0) == nil }
            .prefix(6)
        for dir in recent {
            sub.addItem(ActionItem(Self.shortPlace(dir + "/x")) { [weak self] in self?.fileManually(it, into: dir) })
        }
        if !recent.isEmpty { sub.addItem(.separator()) }
        sub.addItem(ActionItem("Choose Folder…") { [weak self] in
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.canCreateDirectories = true
            panel.prompt = "File Here"
            panel.message = "Where should \(it.name) go?"
            panel.directoryURL = self?.engine.config.libraryURL
            NSApp.activate(ignoringOtherApps: true)
            guard panel.runModal() == .OK, let url = panel.url else { return }
            self?.fileManually(it, into: url.path)
        })
        mi.submenu = sub
        return mi
    }

    func fileManually(_ it: Item, into dir: String) {
        do {
            let done = try engine.fileManually(it.id, into: dir)
            notify("Landfall · Filed", "\(done.name) → \(Self.place(done.path))")
        } catch {
            Log.error("manual filing failed — \(it.name): \(error.localizedDescription)")
            notify("Landfall · Couldn't file \(it.name)", error.localizedDescription)
        }
        refreshBadge()
    }

    func reviewItem(_ it: Item) -> NSMenuItem {
        let d = it.decision
        let target = d?.action == .trash ? "Move to Trash"
            : (d?.destination.map { "→ " + Self.shortPlace($0 + "/x") } ?? "?")
        let mi = ActionItem(Self.short(it.name)).detail(Self.short(target))
        mi.toolTip = [it.name, d?.reason].compactMap { $0 }.joined(separator: "\n")
        mi.image = Self.fileIcon(it.path)
        let sub = NSMenu()
        sub.addItem(ActionItem(d?.action == .trash ? "Move to Trash" : "Apply") { [weak self] in
            _ = try? self?.engine.apply(it.id)
            self?.refreshBadge()
        })
        sub.addItem(fileToMenu(it))
        sub.addItem(ActionItem("Keep Where It Is") { [weak self] in
            try? self?.engine.keep(it.id)
            self?.refreshBadge()
        })
        sub.addItem(ActionItem("Show in Finder") {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: it.path)])
        })
        mi.submenu = sub
        return mi
    }
}

func importSecrets(_ secrets: [Item], engine e: Engine) {
    let alert = NSAlert()
    alert.messageText = "Import \(secrets.count) credential file\(secrets.count == 1 ? "" : "s") to 1Password?"
    alert.informativeText = secrets.map(\.name).joined(separator: "\n")
        + "\n\nEach becomes a Document item; the originals go to the Trash."
        + (OnePassword.cli == nil ? "\n\n" + OnePassword.installHint : "")
    alert.addButton(withTitle: "Import")
    alert.addButton(withTitle: "Cancel")
    alert.icon = NSImage(systemSymbolName: "key.fill", accessibilityDescription: nil)
    NSApp.activate(ignoringOtherApps: true)
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    let failures = secrets.compactMap { it -> String? in
        do { try e.vault(it.id); return nil } catch { return "\(it.name): \(error)" }
    }
    notify("Landfall · 1Password", failures.isEmpty ? "Imported \(secrets.count) items." : failures.joined(separator: "\n"))
}
