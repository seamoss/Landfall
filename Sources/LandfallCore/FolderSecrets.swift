import Foundation

/// Finds keys and credentials inside a folder, so one that holds them isn't treated as ordinary.
/// Deliberately stricter than the check for loose files: folders are full of public certificates,
/// Keynote decks and pages about passwords, and a false alarm here would hold a whole folder.
public enum FolderSecrets {
    /// Files that mean a folder is a code project, where .env files and test keys are normal.
    static let projectMarkers: Set<String> = ["package.json", "pyproject.toml", "Cargo.toml", "go.mod", "Package.swift", "Gemfile"]

    /// Formats that hold private keys and nothing else.
    static let keyStoreExts: Set<String> = ["p12", "pfx", "p8", "ppk", "jks", "keystore", "kdbx"]
    /// Formats that may or may not hold a secret: only what's inside decides.
    static let readableExts: Set<String> = ["", "pem", "key", "ovpn", "json", "txt", "conf", "cfg", "ini", "env"]
    static let maxRead: Int64 = 64 * 1024
    static let maxFilesRead = 300

    /// Relative paths (from `entries`) of the files in `folder` that hold secrets.
    public static func find(in folder: URL, entries: [String]) -> [String] {
        let projects = projectFolders(entries)
        if projects.contains("") || fileExists(folder.appendingPathComponent(".git").path) { return [] }
        var isProject: [String: Bool] = [:]
        func inProject(_ dir: String) -> Bool {
            if dir.isEmpty { return false }
            if let known = isProject[dir] { return known }
            let yes = projects.contains(dir) || fileExists(folder.appendingPathComponent(dir + "/.git").path)
                || inProject((dir as NSString).deletingLastPathComponent)
            isProject[dir] = yes
            return yes
        }
        var reads = 0
        return entries.filter { rel in
            guard mightHoldSecret(rel), !inProject((rel as NSString).deletingLastPathComponent) else { return false }
            if namedAsSecret(rel) { return true }
            guard reads < maxFilesRead, let text = smallFile(folder.appendingPathComponent(rel)) else { return false }
            reads += 1
            return Classifier.secretInText(text, assignments: isEnvFile(rel)) != nil
        }
    }

    /// Files in a zip that are secrets going by their names. Nothing is unpacked, so a key with an
    /// ordinary name isn't recognized until it's unzipped.
    public static func find(inArchive entries: [String]) -> [String] {
        let files = archiveFiles(entries)
        var projects = projectFolders(files)
        for e in entries { if let r = e.range(of: "(^|/)\\.git/", options: .regularExpression) { projects.insert(String(e[..<r.lowerBound])) } }
        return files.filter { rel in
            guard mightHoldSecret(rel), namedAsSecret(rel) else { return false }
            var dir = (rel as NSString).deletingLastPathComponent
            while !projects.contains(dir) {
                if dir.isEmpty { return true }
                dir = (dir as NSString).deletingLastPathComponent
            }
            return false
        }
    }

    /// What's really in a zip: no folders, no Finder leftovers.
    static func archiveFiles(_ entries: [String]) -> [String] {
        entries.filter { !$0.hasSuffix("/") && !$0.hasPrefix("__MACOSX") && !$0.hasSuffix(".DS_Store") }
    }

    /// Everything here is a key or something that goes with one (`config`, `known_hosts`, public halves).
    static func isKeysOnly(_ entries: [String], secrets: [String]) -> Bool {
        let found = Set(secrets)
        return !found.isEmpty && entries.allSatisfy { found.contains($0) || isCompanion($0) }
    }

    static func isCompanion(_ rel: String) -> Bool {
        (rel as NSString).lastPathComponent
            .matches("(?i)^(config|known_hosts(\\.old)?|authorized_keys|readme(\\.(md|txt))?|.+\\.(pub|crt|cer|csr|pem))$")
    }

    private static func projectFolders(_ entries: [String]) -> Set<String> {
        Set(entries.filter { projectMarkers.contains(($0 as NSString).lastPathComponent) }
            .map { ($0 as NSString).deletingLastPathComponent })
    }

    private static func isEnvFile(_ rel: String) -> Bool {
        (rel as NSString).lastPathComponent.matches("(?i)^(\\.env(\\..+)?|.+\\.env)$")
    }

    private static func mightHoldSecret(_ rel: String) -> Bool {
        let name = (rel as NSString).lastPathComponent
        if name.matches("(?i)(example|sample|template)") { return false }
        let ext = (name as NSString).pathExtension.lowercased()
        return keyStoreExts.contains(ext) || readableExts.contains(ext) || isEnvFile(rel) || namedAsSecret(rel)
    }

    private static func namedAsSecret(_ rel: String) -> Bool {
        let name = (rel as NSString).lastPathComponent
        return keyStoreExts.contains((name as NSString).pathExtension.lowercased())
            || name.matches("(?i)^id_(rsa|ed25519|ecdsa|dsa)$")
            || name.matches("(?i)^client_secret.*\\.json$")
            || name.matches("(?i)(backup|recovery)[-_ ]?codes?.*\\.(txt|pdf|csv)$")
    }

    /// Contents of a small regular file. Never a pipe or device, and never something only in iCloud
    /// (reading that would download it).
    private static func smallFile(_ url: URL) -> String? {
        var st = stat()
        guard lstat(url.path, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG,
              st.st_flags & UInt32(SF_DATALESS) == 0, st.st_size > 0, Int64(st.st_size) <= maxRead else { return nil }
        return Inspector.readHead(url)
    }
}
