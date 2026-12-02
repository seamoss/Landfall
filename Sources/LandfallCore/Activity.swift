import Foundation

/// What Landfall is busy with right now, for the menu bar: long work (measuring, planning, applying a
/// batch, asking Claude) says when it starts and ends, and every move that files something says so.
/// Main thread only; `begin`/`end` from elsewhere hop onto it.
public final class Activity {
    public static let shared = Activity()

    public struct Task: Equatable {
        public let id: UUID
        public let label: String
        public let started: Date
    }

    public private(set) var tasks: [Task] = []
    /// Something started or finished.
    public var onChange: (() -> Void)?
    /// Something was just filed (moved into place).
    public var onLanded: (() -> Void)?

    /// The oldest work still running: what the menu shows.
    public var current: Task? { tasks.first }

    @discardableResult
    public func begin(_ label: String) -> UUID {
        let t = Task(id: UUID(), label: label, started: Date())
        onMain {
            self.tasks.append(t)
            self.onChange?()
        }
        return t.id
    }

    public func end(_ id: UUID) {
        onMain {
            self.tasks.removeAll { $0.id == id }
            self.onChange?()
        }
    }

    public func landed() {
        onMain { self.onLanded?() }
    }

    private func onMain(_ f: @escaping () -> Void) {
        if Thread.isMainThread { f() } else { DispatchQueue.main.async(execute: f) }
    }
}
