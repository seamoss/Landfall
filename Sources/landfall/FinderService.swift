import AppKit
import LandfallCore

/// "File with Landfall" when you right-click in Finder (a macOS Service, declared in Info.plist).
extension Agent {
    func offerFinderService() {
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
    }

    @objc func fileWithLandfall(_ pboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        let urls = pboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        guard !urls.isEmpty else {
            error.pointee = "Landfall didn't get any files."
            return
        }
        // Finder waits for this method, so answer now and file afterwards.
        Task { @MainActor in await self.fileRequested(urls) }
    }

    @MainActor
    func fileRequested(_ urls: [URL]) async {
        let busy = Activity.shared.begin(urls.count == 1 ? "Filing \(urls[0].lastPathComponent)" : "Filing \(urls.count) items")
        var results: [(url: URL, result: FileRequestResult)] = []
        for u in urls { results.append((u, await engine.fileRequested(u))) }
        Activity.shared.end(busy)
        // Shown even with toasts off: you asked, so you get an answer.
        for m in fileRequestToasts(results) { m.isReceipt ? toaster?.enqueue(m) : toaster?.show(m) }
    }
}

/// Receipts for what was filed, and at most one card each for what needs a folder, the Trash, or nothing.
func fileRequestToasts(_ results: [(url: URL, result: FileRequestResult)]) -> [ToastModel] {
    var out: [ToastModel] = []
    var unplaced: [(URL, String)] = [], trash: [(URL, String)] = [], left: [(URL, String)] = []
    for (url, r) in results {
        switch r {
        case .filed(let it): out.append(receiptToast(it))
        case .noHome(let why): unplaced.append((url, why))
        case .suggestsTrash(let why): trash.append((url, why))
        case .alreadyThere(let place): left.append((url, "already in \(place)"))
        case .refused(let why): left.append((url, why))
        }
    }
    func card(_ items: [(URL, String)], _ subtitle: String, _ actions: [FileAction]) {
        guard let first = items.first else { return }
        let one = items.count == 1
        let why = one ? first.1.prefix(1).uppercased() + first.1.dropFirst()
            : items.prefix(3).map { "\($0.0.lastPathComponent): \($0.1)" }.joined(separator: "\n") + (items.count > 3 ? "\nand \(items.count - 3) more" : "")
        var m = ToastModel(itemId: nil, url: first.0, name: one ? first.0.lastPathComponent : "\(items.count) items",
                           kind: .other, subtitle: subtitle, trust: TrustInfo(), suggestion: why,
                           actions: actions, decision: nil, editor: nil)
        m.paths = items.map(\.0.path)
        out.append(m)
    }
    card(unplaced, "Where should \(unplaced.count == 1 ? "this" : "these") go?", [FileAction(.chooseFolder, "Choose Folder…"), FileAction(.dismiss, "Leave")])
    card(trash, "Move to the Trash?", [FileAction(.trashPicked, "Move to Trash"), FileAction(.chooseFolder, "Choose Folder…"), FileAction(.dismiss, "Leave")])
    card(left, "Left in place", [FileAction(.dismiss, "OK")])
    return out
}
