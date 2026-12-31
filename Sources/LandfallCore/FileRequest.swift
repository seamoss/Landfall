import Foundation

/// How a "File with Landfall" request for one item ended.
public enum FileRequestResult {
    case filed(Item)
    /// It's already where Landfall would put it.
    case alreadyThere(String)
    /// The rules would trash it. Nothing happened: "File" never means Trash without another click.
    case suggestsTrash(String)
    /// No confident home; you can choose a folder.
    case noHome(String)
    /// Landfall won't move this.
    case refused(String)
}

/// Filing something you picked yourself, wherever it is: Finder's "File with Landfall", `landfall file`.
extension Engine {
    /// Why Landfall won't move this at all, or nil. Beyond Never Touch, that's anything a right-click could
    /// reach that isn't a loose file or folder of yours: system files, parts of a project, the library's layout.
    public func fileRequestRefusal(_ url: URL) -> String? {
        // Checked before `normalize`, which would follow the link and move what it points to.
        if (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true { return "it's a symbolic link" }
        let path = normalize(url.path)
        guard let q = Inspector.quick(URL(fileURLWithPath: path)) else { return "it's no longer there" }
        if let off = config.neverTouchFolder(containing: path) {
            return "it's in \(Paths.pretty(off)), which is on your Never Touch list"
        }
        let library = config.libraryURL.path
        let dev = classifier.dir(config.folders.dev)
        let anchors = [home, library, dev] + config.roots.map { $0.url.path } + config.neverTouch.map(normalize)
        if q.isDir, anchors.contains(where: { $0 == path || $0.hasPrefix(path + "/") }) {
            return "it's one of the folders Landfall works with, or contains one"
        }
        if path.hasPrefix(dev + "/") { return "it's part of a project in \(Paths.pretty(dev))" }
        let watched = locate(path)
        guard path.hasPrefix(home + "/") || watched != nil else { return "it's outside your home folder" }
        if path.hasPrefix(home + "/") {
            let rel = path.dropFirst(home.count + 1).split(separator: "/")
            if rel.contains(where: { $0.hasPrefix(".") }) { return "it's hidden" }
            let cloud = rel.count > 2 && ["Mobile Documents", "CloudStorage"].contains(String(rel[1]))
            if rel.first == "Library", !cloud { return "it belongs to macOS or an app" }
        }
        if q.isDir, path.hasPrefix(library + "/") { return "it's already a folder in \(Paths.pretty(library))" }
        // Inside a repository or an app, a file is part of something bigger.
        var parent = URL(fileURLWithPath: path).deletingLastPathComponent()
        while parent.path.count > 1, !anchors.contains(parent.path) {
            if fileExists(parent.appendingPathComponent(".git").path) { return "it's part of the project \(parent.lastPathComponent)" }
            if (try? parent.resourceValues(forKeys: [.isPackageKey]))?.isPackage == true { return "it's inside \(parent.lastPathComponent)" }
            parent.deleteLastPathComponent()
        }
        return nil
    }

    /// Read one item (text, OCR, calendar). Slow for images, so it runs off the main thread.
    func requestFacts(_ path: String, firstSeen: Date?) -> ItemFacts? {
        guard var f = Inspector.full(URL(fileURLWithPath: path)) else { return nil }
        enrich(&f, firstSeen: firstSeen)
        return f
    }

    /// File something you picked into the library for good, in any mode: you asked for it (ADR 0013).
    /// A Desktop item goes to its lasting home, not a dated folder.
    @MainActor
    public func fileRequested(_ url: URL) async -> FileRequestResult {
        if let why = fileRequestRefusal(url) { return .refused(why) }
        let path = normalize(url.path)
        let seen = ledger.activeItem(atPath: path)?.firstSeen
        let read = await Task.detached(priority: .userInitiated) { self.requestFacts(path, firstSeen: seen) }.value
        guard let f = read else { return .refused("Landfall can't read it") }

        var root = locate(path).map(\.root) ?? RootConfig(name: "finder", path: (path as NSString).deletingLastPathComponent,
                                                          role: .intake, graceSeconds: 0)
        root.filing = Filing(mode: .library)
        var d = classifier.classify(f, root: root)
        if smartFilingApplies(f, d) {
            let busy = Activity.shared.begin("Smart Filing \(f.name)")
            if var smart = try? await AIAdvisor.suggest(f, decision: d, config: config), smart.confidence >= 0.6 {
                if smart.newName == nil { smart.newName = Renamer.suggest(f) }
                d = smart
                countSmartCall()
            }
            Activity.shared.end(busy)
        }
        // The watcher may have filed it, or you may have moved it, while it was being read.
        if let why = fileRequestRefusal(url) { return .refused(why) }

        switch d.action {
        case .trash: return .suggestsTrash(d.reason)
        case .hold: return .noHome(d.reason)
        case .ignore: return f.tags.contains { $0.caseInsensitiveCompare("Keep") == .orderedSame } || d.rule != "ignore"
            ? .noHome(d.reason) : .refused(d.reason)
        case .move: break
        }
        guard let dest = d.destination.map(normalize) else { return .noHome(d.reason) }
        let here = (path as NSString).deletingLastPathComponent
        // In the right folder, or somewhere more specific below it.
        if here == dest || here.hasPrefix(dest + "/") { return .alreadyThere(Paths.pretty(here)) }
        do {
            let id = try carryOutRequest(path, d)
            ledger.update(id, ["hash": f.hash, "size": f.size, "uti": f.uti, "origin": f.origins.first])
            indexContent(id, f, d)
            return .filed(ledger.item(id)!)
        } catch {
            Log.error("couldn't file \(f.name): \(error.localizedDescription)")
            return .refused(error.localizedDescription)
        }
    }

    /// Put something you picked in a folder you chose.
    public func fileRequested(_ url: URL, into folder: String) throws -> Item {
        if let why = fileRequestRefusal(url) { throw LandfallError.action("\(url.lastPathComponent): \(why)") }
        let path = normalize(url.path)
        let dest = normalize(folder)
        guard (path as NSString).deletingLastPathComponent != dest else {
            throw LandfallError.action("\(url.lastPathComponent) is already in \(Paths.pretty(dest))")
        }
        guard dest != path, !dest.hasPrefix(path + "/") else {
            throw LandfallError.action("\(url.lastPathComponent) can't go inside itself")
        }
        try guardNeverTouch(path, dest)
        return try fileManually(ledger.activeItem(atPath: path)?.id ?? track(path, reason: "you picked it in Finder"), into: dest)
    }

    /// Trash something you picked, after you confirmed.
    public func trashRequested(_ url: URL, reason: String) throws -> Item {
        if let why = fileRequestRefusal(url) { throw LandfallError.action("\(url.lastPathComponent): \(why)") }
        let id = try carryOutRequest(normalize(url.path), Decision(action: .trash, confidence: 1, rule: "finder", reason: reason))
        return ledger.item(id)!
    }

    private func carryOutRequest(_ path: String, _ d: Decision) throws -> Int64 {
        try guardNeverTouch(path, d.destination)
        let id = ledger.activeItem(atPath: path)?.id ?? track(path, reason: "you picked it in Finder")
        pending[path] = nil
        try execute(id, path: path, d)
        return id
    }
}
