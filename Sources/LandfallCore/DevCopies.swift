import Darwin
import Foundation

/// Finds things that already exist, byte for byte, in your code projects. Only ever reads: nothing in `Dev`
/// is moved, changed or recorded.
public enum DevCopies {
    /// Rebuilt or thrown away on their own, so a copy in one of these isn't one to rely on.
    static let passing: Set<String> = Space.rebuildable.union([".git", ".build", "build", "dist", "target", "DerivedData", "Pods", "__pycache__", "worktrees"])
    static let maxFolderFiles = 2000

    /// For each of `items` (files or folders) with an identical copy under `dev`: where that copy is.
    /// Safe to call off the main thread.
    public static func find(_ items: [URL], in dev: URL, neverTouch: [String] = []) -> [String: String] {
        let off = neverTouch.map(normalize)
        let devPath = normalize(dev.path)
        var wanted: [(path: String, files: [File], isDir: Bool)] = []
        for u in items {
            let p = normalize(u.path)
            guard !p.hasPrefix(devPath + "/"), let c = contents(p), c.files.contains(where: { $0.size > 0 }) else { continue }
            wanted.append((p, c.files, c.isDir))
        }
        guard !wanted.isEmpty else { return [:] }

        // One walk, keeping only files as big as one we're looking for: a folder is looked up by its largest file.
        let sizes = Set(wanted.map { largest($0.files).size })
        var bySize: [Int64: [String]] = [:]
        walk(devPath, enter: { path, name in !passing.contains(name) && !off.contains { path == $0 || path.hasPrefix($0 + "/") } }) { path, size, kind in
            if kind == .file, sizes.contains(size) { bySize[size, default: []].append(path) }
            return true
        }

        var hashes: [String: String?] = [:]
        func hash(_ p: String) -> String? {
            if let known = hashes[p] { return known }
            let h = Inspector.sha256(URL(fileURLWithPath: p))
            hashes[p] = h
            return h
        }
        func same(_ a: String, _ b: String) -> Bool { hash(a).map { $0 == hash(b) } ?? false }

        var out: [String: String] = [:]
        for w in wanted {
            let key = largest(w.files)
            let hits = (bySize[key.size] ?? []).sorted()
            if !w.isDir {
                out[w.path] = hits.first { same(w.path, $0) }
                continue
            }
            out[w.path] = hits.lazy.filter { $0.hasSuffix("/" + key.rel) }.map { String($0.dropLast(key.rel.count + 1)) }
                .first { dir in
                    dir.hasPrefix(devPath + "/")
                        && w.files.allSatisfy { fileSize(dir + "/" + $0.rel) == $0.size }
                        && w.files.allSatisfy { same(w.path + "/" + $0.rel, dir + "/" + $0.rel) }
                }
        }
        return out
    }

    struct File { let rel: String; let size: Int64 }

    static func largest(_ files: [File]) -> File { files.max { ($0.size, $1.rel) < ($1.size, $0.rel) }! }

    /// Every file in an item, or nil if it can't be compared whole: a git repository (its history may be only
    /// here), links, files that aren't downloaded, or too many files.
    static func contents(_ path: String) -> (files: [File], isDir: Bool)? {
        var st = stat()
        guard lstat(path, &st) == 0, st.st_flags & UInt32(SF_DATALESS) == 0 else { return nil }
        if st.st_mode & S_IFMT == S_IFREG { return ([File(rel: "", size: st.st_size)], false) }
        guard st.st_mode & S_IFMT == S_IFDIR else { return nil }
        var files: [File] = []
        var whole = true
        walk(path, enter: { _, name in
            if name == ".git" { whole = false }
            return whole
        }) { p, size, kind in
            if p.hasSuffix("/.DS_Store") { return true }
            // A linked worktree or submodule has a .git file instead of a folder.
            if kind != .file || p.hasSuffix("/.git") || files.count >= maxFolderFiles { whole = false; return false }
            files.append(File(rel: String(p.dropFirst(path.count + 1)), size: size))
            return true
        }
        return whole ? (files, true) : nil
    }

    static func fileSize(_ path: String) -> Int64? {
        var st = stat()
        guard lstat(path, &st) == 0, st.st_mode & S_IFMT == S_IFREG, st.st_flags & UInt32(SF_DATALESS) == 0 else { return nil }
        return st.st_size
    }

    enum Kind { case file, other }

    /// Walk without following links. `visit` returns false to stop; `enter` decides whether to go into a folder.
    static func walk(_ root: String, enter: (String, String) -> Bool, visit: (String, Int64, Kind) -> Bool) {
        guard let croot = strdup(root) else { return }
        defer { free(croot) }
        var argv: [UnsafeMutablePointer<CChar>?] = [croot, nil]
        guard let fts = fts_open(&argv, FTS_PHYSICAL | FTS_NOCHDIR, nil) else { return }
        defer { fts_close(fts) }
        while let e = fts_read(fts) {
            let info = Int32(e.pointee.fts_info)
            if info == FTS_DP { continue }
            let path = String(cString: e.pointee.fts_path)
            if info == FTS_D {
                if e.pointee.fts_level > 0, !enter(path, (path as NSString).lastPathComponent) { fts_set(fts, e, FTS_SKIP) }
                continue
            }
            guard let st = e.pointee.fts_statp, info != FTS_NS else {
                if !visit(path, 0, .other) { return }
                continue
            }
            let plain = info == FTS_F && st.pointee.st_mode & S_IFMT == S_IFREG && st.pointee.st_flags & UInt32(SF_DATALESS) == 0
            if !visit(path, st.pointee.st_size, plain ? .file : .other) { return }
        }
    }
}
