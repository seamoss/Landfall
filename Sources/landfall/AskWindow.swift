import AppKit
import LandfallCore
import SwiftUI

/// Ask Landfall: say what you want done in plain words, review Claude's plan, then apply it.
final class AskModel: ObservableObject {
    enum Phase: Equatable { case idle, asking(started: Date), planned, applying(done: Int, total: Int), done }

    let engine: Engine
    @Published var request = ""
    @Published var phase: Phase = .idle
    @Published var plan: Ask.Plan?
    /// Steps ticked for Apply. Moves start ticked; the Trash is always your own tick.
    @Published var selected: Set<Int> = []
    @Published var applied: [Int64] = []
    @Published var status = ""
    @Published var error = ""

    init(engine: Engine) { self.engine = engine }

    var busy: Bool {
        switch phase { case .asking, .applying: return true; default: return false }
    }

    /// Ask Landfall sends a list of file names to Anthropic, so it asks once, saying exactly what.
    static func confirm(listed: Int) -> Bool {
        let key = "askLandfallConsent"
        if UserDefaults.standard.bool(forKey: key) { return true }
        let alert = NSAlert()
        alert.messageText = "Send a list of your files to Anthropic?"
        alert.informativeText = """
        Ask Landfall sends your request to Claude, Anthropic's AI, with a list of what's in Downloads, on the \
        Desktop and loose in Documents (\(listed) items now): each item's name, kind, size, last-modified date \
        and folder, and your library's folder names.

        Never sent: what's inside any file, anything in your Never Touch folders, and credentials or other \
        private files. Requests use your own API key, under your Anthropic account and its data policies. \
        Nothing moves until you review the plan and click Apply.
        """
        alert.addButton(withTitle: "Continue")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return false }
        UserDefaults.standard.set(true, forKey: key)
        return true
    }

    func ask() {
        let text = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !busy else { return }
        error = ""
        status = ""
        guard Keychain.apiKey() != nil else {
            error = "Ask Landfall uses your Anthropic API key. Add one in Settings › Smart Filing."
            return
        }
        let (items, truncated) = Ask.inventory(engine)
        guard Self.confirm(listed: items.count) else { return }
        let config = engine.config
        phase = .asking(started: Date())
        plan = nil
        let busy = Activity.shared.begin("Ask Landfall: planning")
        Log.info("ask: \(text) (\(items.count) items listed)")
        Task {
            do {
                let p = try await Ask.plan(text, items: items, truncated: truncated, config: config)
                await MainActor.run {
                    Activity.shared.end(busy)
                    self.plan = p
                    self.selected = Set(p.steps.filter { $0.action == .move }.map(\.id))
                    self.phase = .planned
                    Log.info("ask: planned \(p.steps.count) steps, dropped \(p.dropped.count)")
                }
            } catch {
                await MainActor.run {
                    Activity.shared.end(busy)
                    self.error = "\(error)"
                    self.phase = .idle
                    Log.error("ask failed: \(error)")
                }
            }
        }
    }

    func toggle(_ s: Ask.Step) {
        if selected.contains(s.id) { selected.remove(s.id) } else { selected.insert(s.id) }
    }

    /// One step per turn of the main run loop: the window keeps drawing, and the ledger stays on the main thread.
    func apply() {
        guard let plan else { return }
        let work = plan.steps.filter { selected.contains($0.id) }
        guard !work.isEmpty else { return }
        var done: [Int64] = []
        var failures: [String] = []
        let busy = Activity.shared.begin("Ask Landfall: moving \(work.count) item\(work.count == 1 ? "" : "s")")
        func step(_ i: Int) {
            guard i < work.count else {
                Activity.shared.end(busy)
                applied = done
                phase = .done
                let moved = done.count
                status = "\(moved) item\(moved == 1 ? "" : "s") done" + (failures.isEmpty ? "" : " · \(failures.count) couldn't be moved (see the log)")
                Log.info("ask: applied \(moved), failed \(failures.count)")
                return
            }
            phase = .applying(done: i, total: work.count)
            DispatchQueue.main.async { [self] in
                do { done.append(try engine.applyAsk(work[i], request: plan.request).id) } catch {
                    failures.append(work[i].item.name)
                    Log.error("ask apply failed — \(work[i].item.name): \(error.localizedDescription)")
                }
                step(i + 1)
            }
        }
        step(0)
    }

    func undoAll() {
        var failed = 0
        for id in applied.reversed() {
            do { _ = try engine.undo(id) } catch {
                failed += 1
                Log.error("ask undo failed — #\(id): \(error.localizedDescription)")
            }
        }
        status = failed == 0 ? "Undone — everything is back where it was" : "Undone, except \(failed) (see the log)"
        applied = []
        phase = .planned
    }

    func startOver() {
        plan = nil
        selected = []
        applied = []
        status = ""
        error = ""
        phase = .idle
    }
}

struct AskView: View {
    @ObservedObject var model: AskModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            prompt
            Divider()
            content
            Divider()
            footer
        }
        .frame(minWidth: 640, minHeight: 440)
        .onAppear { focused = true }
        // Once there's a plan, the plan has the attention: leave the field (and close any typing panels).
        .onChange(of: model.phase) { _, phase in
            guard case .planned = phase else { return }
            focused = false
        }
    }

    private var prompt: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ask Landfall").font(.title2.weight(.semibold))
            Text("Say what to do with what's in Downloads, on the Desktop or loose in Documents. Claude plans it from file names; you review the plan before anything moves.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                TextField("e.g. Put all the PDFs on the Desktop in a folder called Papers in Documents", text: $model.request)
                    .textFieldStyle(.roundedBorder)
                    // A request, not prose: no autocorrect, and no Writing Tools panel floating over the plan.
                    .autocorrectionDisabled()
                    .modifier(NoWritingTools())
                    .focused($focused)
                    .onSubmit { model.ask() }
                    // The plan below belongs to this exact request: New Request makes it editable again.
                    .disabled(model.busy || model.plan != nil)
                Button("Plan") { model.ask() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(model.busy || model.plan != nil || model.request.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if !model.error.isEmpty {
                Label(model.error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color(nsColor: .systemOrange))
                    .font(.callout)
            }
        }
        .padding(16)
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .asking(let started):
            VStack(spacing: 12) {
                ProgressView()
                TimelineView(.periodic(from: started, by: 1)) { ctx in
                    Text("Asking Claude for a plan… \(Int(ctx.date.timeIntervalSince(started)))s")
                        .foregroundStyle(.secondary).monospacedDigit()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .idle:
            ContentUnavailableView("No plan yet", systemImage: "text.bubble",
                                   description: Text("Describe what you'd like done, then press Plan."))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        default:
            if let plan = model.plan { planView(plan) }
        }
    }

    private func planView(_ plan: Ask.Plan) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                if !plan.summary.isEmpty { Text(plan.summary).font(.headline) }
                Text("\(plan.steps.count) step\(plan.steps.count == 1 ? "" : "s") from \(plan.listed) items listed"
                     + (plan.truncated ? " (the \(Ask.maxItems) most recently changed)" : ""))
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(plan.dropped, id: \.self) { d in
                    Label("Not in the plan: \(d)", systemImage: "nosign").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            if plan.steps.isEmpty {
                ContentUnavailableView("Nothing to do", systemImage: "checkmark.circle",
                                       description: Text("Nothing listed matched the request."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(plan.steps) { stepRow($0) }.listStyle(.inset)
            }
        }
    }

    private func stepRow(_ s: Ask.Step) -> some View {
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(get: { model.selected.contains(s.id) }, set: { _ in model.toggle(s) }))
                .toggleStyle(.checkbox).labelsHidden()
                .disabled(model.phase != .planned)
            Image(nsImage: NSWorkspace.shared.icon(forFile: s.item.path)).resizable().frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(s.item.name).lineLimit(1).truncationMode(.middle)
                Text([s.item.place, s.why].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 12)
            Group {
                if s.action == .trash {
                    Label("Trash", systemImage: "trash").foregroundStyle(Color(nsColor: .systemRed))
                } else {
                    Label(Ask.label(for: s.destination ?? "", config: model.engine.config) + (s.newName.map { " as \($0)" } ?? ""),
                          systemImage: "arrow.turn.down.right")
                        .foregroundStyle(Color.accentColor)
                }
            }
            .font(.callout).lineLimit(1).truncationMode(.head)
            .frame(maxWidth: 300, alignment: .trailing)
        }
        .padding(.vertical, 1)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if case .applying(let done, let total) = model.phase {
                ProgressView(value: Double(done), total: Double(max(total, 1))).frame(width: 140)
                Text("Moving \(done + 1) of \(total)").monospacedDigit()
            } else if let plan = model.plan, model.phase == .planned || model.phase == .done {
                let n = model.selected.count
                Text(model.phase == .done ? model.status : "\(n) of \(plan.steps.count) selected")
                    .lineLimit(1)
                if model.phase == .planned, !model.status.isEmpty { Text(model.status).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer()
            if model.plan != nil, !model.busy { Button("New Request") { model.startOver() } }
            if !model.applied.isEmpty, model.phase == .done { Button("Undo All") { model.undoAll() } }
            if model.phase == .planned {
                Button("Apply") { model.apply() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.selected.isEmpty)
            }
        }
        .padding(12)
    }
}

struct NoWritingTools: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) { content.writingToolsBehavior(.disabled) } else { content }
    }
}

final class AskWindowController: NSWindowController, NSWindowDelegate {
    static var shared: AskWindowController?

    static func show(engine: Engine) {
        if shared == nil { shared = AskWindowController(engine: engine) }
        NSApp.activate(ignoringOtherApps: true)
        shared?.showWindow(nil)
        shared?.window?.makeKeyAndOrderFront(nil)
    }

    let model: AskModel

    init(engine: Engine) {
        model = AskModel(engine: engine)
        let window = NSWindow(contentViewController: NSHostingController(rootView: AskView(model: model)))
        window.title = "Ask Landfall"
        window.setContentSize(NSSize(width: 720, height: 540))
        window.styleMask.insert(.resizable)
        window.center()
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) { fatalError() }

    func windowWillClose(_ notification: Notification) { Self.shared = nil }
}
