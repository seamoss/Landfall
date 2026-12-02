import Foundation

/// Ask Landfall: a request in plain words ("put all the PDFs on the Desktop in a folder in Documents")
/// becomes a plan of moves you review before anything happens. Claude sees a list of what's in the
/// watched folders (names, kinds, sizes, dates, where they are), never file contents. Its plan can only
/// name listed items and only move them into the library or a watched folder; everything else is dropped.
/// Applying goes through `Engine.execute`, so each move is recorded, undoable and Never Touch-checked.
public enum Ask {
    /// The most items one request lists; past this, the most recently changed ones.
    public static let maxItems = 500

    /// Something Claude may plan for, numbered for its answer.
    public struct Item: Equatable {
        public let id: Int
        public let path: String
        public let name: String
        public let kind: String
        public let isDir: Bool
        public let size: Int64
        public let modified: Date?
        /// Where it is, for the prompt and the preview: "Desktop", "Desktop/2026-10-12", "Downloads".
        public let place: String
    }

    public enum Action: String, Equatable { case move, trash }

    public struct Step: Equatable, Identifiable {
        public var id: Int { item.id }
        public let item: Item
        public let action: Action
        /// Absolute folder for a move.
        public let destination: String?
        public let newName: String?
        public let why: String
    }

    public struct Plan: Equatable {
        public let request: String
        public let summary: String
        public let steps: [Step]
        /// What Claude proposed that Landfall refused, in words.
        public let dropped: [String]
        /// How many items were listed, and whether the list was cut to `maxItems`.
        public let listed: Int
        public let truncated: Bool
    }

    // MARK: What Claude sees

    /// Everything a request can act on: loose items on the Desktop and in Downloads, what's in the
    /// Desktop's dated folders, and loose files at the top of the library. Never Touch folders, hidden
    /// files and anything private (credentials, other people's résumés) are left out.
    public static func inventory(_ e: Engine) -> (items: [Item], truncated: Bool) {
        var urls: [(URL, String)] = []
        let fm = FileManager.default
        for r in e.config.roots {
            let kids = (try? fm.contentsOfDirectory(at: r.url, includingPropertiesForKeys: [.isDirectoryKey],
                                                    options: [.skipsHiddenFiles])) ?? []
            for k in kids {
                let isDir = (try? k.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                if r.role == .library && isDir { continue }                       // the library's folders stay put
                if Inspector.xattr(k.path, Classifier.cabinetMarker) != nil { continue }  // listed item by item below
                urls.append((k, r.url.lastPathComponent))
            }
        }
        urls += e.organizerList().map { ($0.url, "Desktop/" + $0.cabinet) }

        var out: [(url: URL, place: String, mod: Date?)] = []
        for (u, place) in urls {
            let p = normalize(u.path)
            guard e.config.neverTouchFolder(containing: p) == nil, e.config.recentShelf.map(normalize) != p,
                  !u.lastPathComponent.hasPrefix(".") else { continue }
            if let d = e.ledger.activeItem(atPath: p)?.decision,
               d.flags.contains("sensitive") || d.flags.contains("noAI") || d.rule == "credential" { continue }
            let mod = (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            out.append((URL(fileURLWithPath: p), place, mod))
        }
        let truncated = out.count > maxItems
        if truncated { out = Array(out.sorted { ($0.mod ?? .distantPast) > ($1.mod ?? .distantPast) }.prefix(maxItems)) }
        out.sort { $0.place == $1.place ? $0.url.lastPathComponent < $1.url.lastPathComponent : $0.place < $1.place }
        let items = out.enumerated().compactMap { i, x -> Item? in
            guard let q = Inspector.quick(x.url) else { return nil }
            return Item(id: i + 1, path: x.url.path, name: x.url.lastPathComponent,
                        kind: q.isDir ? "Folder" : kindLabel(x.url), isDir: q.isDir, size: q.size,
                        modified: x.mod, place: x.place)
        }
        return (items, truncated)
    }

    static func kindLabel(_ u: URL) -> String {
        let ext = u.pathExtension.lowercased()
        return ext.isEmpty ? "File" : ext.uppercased()
    }

    /// The exact text sent with the request (shown by `landfall ask --dry-run`).
    public static func prompt(_ request: String, items: [Item], config: Config) -> String {
        let lib = config.libraryURL.lastPathComponent
        var lines = ["Request: \(request)", "", "Items (number | where | name | kind | size | last modified):"]
        for it in items {
            let mod = it.modified.map { formatDate($0, "yyyy-MM-dd") } ?? "-"
            lines.append("\(it.id) | \(it.place) | \(it.name) | \(it.kind) | \(it.isDir ? "-" : formatBytes(it.size)) | \(mod)")
        }
        lines.append("")
        lines.append("Places you can move things to: \(destinationRoots(config).map(\.label).joined(separator: ", ")).")
        lines.append("Existing folders in \(lib):")
        lines += AIAdvisor.libraryFolders(config).map { "- \(lib)/\($0)" }
        return lines.joined(separator: "\n")
    }

    /// Where a plan may move things: the library, and the watched folders, by their folder names.
    static func destinationRoots(_ config: Config) -> [(label: String, path: String)] {
        var out = [(config.libraryURL.lastPathComponent, config.libraryURL.path)]
        for r in config.roots where !out.contains(where: { $0.1 == r.url.path }) {
            out.append((r.url.lastPathComponent, r.url.path))
        }
        return out
    }

    /// A destination as the person would say it: "Documents/Receipts", "Desktop/Papers".
    public static func label(for folder: String, config: Config) -> String {
        for (label, root) in destinationRoots(config).sorted(by: { $0.path.count > $1.path.count }) {
            if folder == root { return label }
            if folder.hasPrefix(root + "/") { return label + folder.dropFirst(root.count) }
        }
        return Paths.pretty(folder)
    }

    static let system = """
    You plan file moves for Landfall, a Mac app that files what lands in Downloads, Desktop and Documents. \
    The person describes what they want in plain words; you answer with the moves that do it, which they \
    review before anything happens.

    Use only the numbered items listed, and only the ones the request is about: leave everything else out \
    of the plan. Each step either moves an item into a folder or moves it to the Trash. Write a destination \
    as a path that starts with one of the places listed (for example "Documents/Receipts/2026"); folders \
    that don't exist yet are created. Prefer existing folders when they fit, and use the folder names the \
    person gives. Only send things to the Trash when the request clearly asks for it. Leave rename empty \
    unless the request asks for new names. Keep each step's "why" to a few words.

    If nothing listed matches the request, return no steps and say so in the summary. The summary is one \
    plain sentence describing the plan.
    """

    static let schema: [String: Any] = [
        "type": "object",
        "properties": [
            "summary": ["type": "string"],
            "steps": [
                "type": "array",
                "items": [
                    "type": "object",
                    "properties": [
                        "item": ["type": "integer", "description": "The item's number from the list"],
                        "action": ["type": "string", "enum": ["move", "trash"]],
                        "destination": ["type": "string", "description": "Folder path starting with a listed place; empty for trash"],
                        "rename": ["type": "string", "description": "New name including extension, or empty"],
                        "why": ["type": "string"],
                    ],
                    "required": ["item", "action", "destination", "rename", "why"],
                    "additionalProperties": false,
                ],
            ],
        ],
        "required": ["summary", "steps"],
        "additionalProperties": false,
    ]

    // MARK: Asking

    /// Models that can hand a declined request to another model on the server (Anthropic's fallbacks).
    static let fallbackModels: Set<String> = ["claude-fable-5-2", "claude-fable-5-1", "claude-opus-5-5", "claude-opus-5",
                                              "claude-sonnet-5-5"]

    public static func plan(_ request: String, items: [Item], truncated: Bool, config: Config) async throws -> Plan {
        let text = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw AIAdvisor.Refusal.api("Say what you'd like Landfall to do") }
        guard !items.isEmpty else { throw AIAdvisor.Refusal.api("There's nothing in the watched folders to plan for") }
        guard let key = Keychain.apiKey() else { throw AIAdvisor.Refusal.noKey }

        var body: [String: Any] = [
            "model": config.ai.model,
            "max_tokens": 32000,
            "system": system,
            "output_config": ["effort": "medium", "format": ["type": "json_schema", "schema": schema]],
            "messages": [["role": "user", "content": prompt(text, items: items, config: config)]],
        ]
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 300  // a plan for hundreds of items is a long answer
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        if fallbackModels.contains(config.ai.model) {
            // If a safety check declines, the API retries on a model it picks, inside the same call.
            body["fallbacks"] = "default"
            req.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await URLSession.shared.data(for: req)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
            let msg = (json["error"] as? [String: Any])?["message"] as? String ?? "HTTP \((resp as? HTTPURLResponse)?.statusCode ?? 0)"
            throw AIAdvisor.Refusal.api("Claude API error: \(msg)")
        }
        switch json["stop_reason"] as? String {
        case "refusal": throw AIAdvisor.Refusal.api("Claude declined this request")
        case "max_tokens": throw AIAdvisor.Refusal.api("The plan was too long to finish; try asking about fewer things at once")
        default: break
        }
        let out = (json["content"] as? [[String: Any]] ?? []).first { $0["type"] as? String == "text" }?["text"] as? String
        guard let out, let answer = try? JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any] else {
            throw AIAdvisor.Refusal.api("Claude's answer wasn't valid JSON")
        }
        return validated(answer, request: text, items: items, truncated: truncated, config: config)
    }

    /// Keep only steps that name a listed item once and move it somewhere a plan may go.
    static func validated(_ answer: [String: Any], request: String, items: [Item], truncated: Bool, config: Config) -> Plan {
        let byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        let roots = destinationRoots(config)
        var steps: [Step] = []
        var dropped: [String] = []
        var seen = Set<Int>()
        for raw in answer["steps"] as? [[String: Any]] ?? [] {
            guard let n = raw["item"] as? Int, let it = byID[n] else {
                dropped.append("a step for an item that isn't in the list")
                continue
            }
            guard !seen.contains(n) else { continue }  // one step per item: the first that passes
            let why = (raw["why"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if raw["action"] as? String == "trash" {
                steps.append(Step(item: it, action: .trash, destination: nil, newName: nil, why: why))
                seen.insert(n)
                continue
            }
            var dest = (raw["destination"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            // Also accept a full path or a ~ path, when it points inside one of the places.
            let expanded = normalize(Paths.expand(dest))
            if dest.hasPrefix("/") || dest.hasPrefix("~"),
               let root = roots.sorted(by: { $0.path.count > $1.path.count })
                .first(where: { expanded == $0.path || expanded.hasPrefix($0.path + "/") }) {
                dest = root.label + expanded.dropFirst(root.path.count)
            }
            dest = dest.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            let parts = dest.split(separator: "/").map(String.init)
            guard let first = parts.first, let root = roots.first(where: { $0.label.caseInsensitiveCompare(first) == .orderedSame }),
                  !parts.contains(".."), !parts.contains("."), !dest.hasPrefix("~") else {
                dropped.append("\(it.name): \"\(dest)\" isn't a place Landfall moves things to")
                continue
            }
            let rest = parts.dropFirst()
            let isLibrary = root.path == config.libraryURL.path
            if isLibrary, let top = rest.first, top == config.folders.sensitive || top == config.folders.dev {
                dropped.append("\(it.name): Landfall doesn't move things into \(top) on request")
                continue
            }
            let folder = normalize(([root.path] + rest).joined(separator: "/"))
            if let off = config.neverTouchFolder(containing: folder) {
                dropped.append("\(it.name): \(Paths.pretty(off)) is on the Never Touch list")
                continue
            }
            guard folder != (it.path as NSString).deletingLastPathComponent else { continue }  // already there
            var newName: String?
            let r = (raw["rename"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !r.isEmpty, !r.contains("/"), r != it.name, !r.hasPrefix(".") {
                let ext = (it.name as NSString).pathExtension
                newName = it.isDir || ext.isEmpty || r.lowercased().hasSuffix("." + ext.lowercased()) ? r : r + "." + ext
            }
            steps.append(Step(item: it, action: .move, destination: folder, newName: newName, why: why))
            seen.insert(n)
        }
        return Plan(request: request, summary: (answer["summary"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                    steps: steps, dropped: dropped, listed: items.count, truncated: truncated)
    }
}

extension Engine {
    /// Carry out one step of an Ask Landfall plan: an ordinary recorded, undoable move or trash.
    @discardableResult
    public func applyAsk(_ step: Ask.Step, request: String) throws -> Item {
        guard fileExists(step.item.path) else {
            throw LandfallError.action("\(step.item.name) is no longer at \(Paths.pretty(step.item.path))")
        }
        let quoted = request.count > 80 ? String(request.prefix(80)) + "…" : request
        let d: Decision
        switch step.action {
        case .trash:
            d = Decision(action: .trash, confidence: 1, rule: "ask", reason: "you asked: “\(quoted)”")
        case .move:
            guard let dest = step.destination else { throw LandfallError.action("no destination for \(step.item.name)") }
            d = Decision(action: .move, destination: dest, newName: step.newName, confidence: 1, rule: "ask",
                         reason: "you asked: “\(quoted)”")
        }
        let id = ledger.activeItem(atPath: step.item.path)?.id ?? track(step.item.path, reason: "found when you asked Landfall")
        pending[step.item.path] = nil
        try execute(id, path: step.item.path, d)
        return ledger.item(id)!
    }
}
