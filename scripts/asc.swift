// App Store Connect API, with the key in .appstore/ (see scripts/mas.sh).
//
//   swift scripts/asc.swift build <build-number>            processing state of an uploaded build
//   swift scripts/asc.swift wait <build-number>             wait (up to 60 min) until it has processed
//   swift scripts/asc.swift show                            the macOS version being prepared and its build
//   swift scripts/asc.swift icon <build-number> <out.png>   the icon Apple extracted from a build
//   swift scripts/asc.swift submissions                     review submissions and their states
//   swift scripts/asc.swift withdraw                        take the version out of the review queue
//   swift scripts/asc.swift submit                          submit the version being prepared for review
//   swift scripts/asc.swift attach <version> <build-number> set the version being prepared to <version>
//                                                           and attach that build
//
// Reads ASC_KEY / ASC_KEY_ID / ASC_ISSUER like mas.sh, else .appstore/AuthKey_<id>.p8 and .appstore/issuer.
// Prints no secrets.
import CryptoKit
import Foundation

let appID = "6822514319"  // Landfall File Organizer
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let env = ProcessInfo.processInfo.environment
func fail(_ s: String) -> Never { FileHandle.standardError.write(Data("✗ \(s)\n".utf8)); exit(1) }

// MARK: Key and token

let keyPath = env["ASC_KEY"] ?? {
    let dir = root.appendingPathComponent(".appstore")
    let keys = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasPrefix("AuthKey_") && $0.hasSuffix(".p8") }
    guard keys.count == 1 else { fail("expected one AuthKey_<id>.p8 in .appstore/") }
    return dir.appendingPathComponent(keys[0]).path
}()
let keyID = env["ASC_KEY_ID"] ?? URL(fileURLWithPath: keyPath).deletingPathExtension().lastPathComponent.replacingOccurrences(of: "AuthKey_", with: "")
let issuer = env["ASC_ISSUER"] ?? ((try? String(contentsOf: root.appendingPathComponent(".appstore/issuer"), encoding: .utf8))?
    .trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
guard !issuer.isEmpty else { fail("no issuer ID (ASC_ISSUER or .appstore/issuer)") }

func b64url(_ d: Data) -> String {
    d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
}

func token() -> String {
    guard let pem = try? String(contentsOfFile: keyPath, encoding: .utf8),
          let key = try? P256.Signing.PrivateKey(pemRepresentation: pem) else { fail("couldn't read the API key") }
    let now = Int(Date().timeIntervalSince1970)
    let header = try! JSONSerialization.data(withJSONObject: ["alg": "ES256", "kid": keyID, "typ": "JWT"])
    let claims = try! JSONSerialization.data(withJSONObject: ["iss": issuer, "iat": now, "exp": now + 15 * 60, "aud": "appstoreconnect-v1"])
    let input = b64url(header) + "." + b64url(claims)
    let sig = try! key.signature(for: Data(input.utf8)).rawRepresentation
    return input + "." + b64url(sig)
}

// MARK: Requests

func call(_ method: String, _ path: String, _ body: [String: Any]? = nil) -> [String: Any] {
    var req = URLRequest(url: URL(string: "https://api.appstoreconnect.apple.com" + path)!)
    req.httpMethod = method
    req.setValue("Bearer " + token(), forHTTPHeaderField: "Authorization")
    if let body {
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try! JSONSerialization.data(withJSONObject: body)
    }
    let sem = DispatchSemaphore(value: 0)
    var out: (Data?, URLResponse?) = (nil, nil)
    URLSession.shared.dataTask(with: req) { d, r, _ in out = (d, r); sem.signal() }.resume()
    sem.wait()
    let status = (out.1 as? HTTPURLResponse)?.statusCode ?? 0
    let json = out.0.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
    guard (200..<300).contains(status) else {
        let errs = (json["errors"] as? [[String: Any]] ?? []).map { "\($0["title"] ?? ""): \($0["detail"] ?? "")" }
        fail("\(method) \(path) → HTTP \(status) \(errs.joined(separator: "; "))")
    }
    return json
}

func build(_ number: String) -> (id: String, state: String, version: String)? {
    let r = call("GET", "/v1/builds?filter[app]=\(appID)&filter[version]=\(number)&include=preReleaseVersion&limit=1")
    guard let b = (r["data"] as? [[String: Any]])?.first, let id = b["id"] as? String,
          let a = b["attributes"] as? [String: Any] else { return nil }
    let pre = (r["included"] as? [[String: Any]])?.first { $0["type"] as? String == "preReleaseVersions" }
    let version = (pre?["attributes"] as? [String: Any])?["version"] as? String ?? "?"
    return (id, a["processingState"] as? String ?? "?", version)
}

let args = Array(CommandLine.arguments.dropFirst())
switch args.first {
case "build":
    guard args.count == 2 else { fail("usage: build <build-number>") }
    guard let b = build(args[1]) else { fail("build \(args[1]) isn't in App Store Connect yet") }
    print("\(b.version) (\(args[1])): \(b.state)")

case "wait":
    guard args.count == 2 else { fail("usage: wait <build-number>") }
    let deadline = Date().addingTimeInterval(3600)
    while Date() < deadline {
        if let b = build(args[1]) {
            if b.state == "VALID" { print("\(b.version) (\(args[1])): VALID"); exit(0) }
            if b.state == "FAILED" || b.state == "INVALID" { fail("\(b.version) (\(args[1])): \(b.state)") }
        }
        Thread.sleep(forTimeInterval: 60)
    }
    fail("build \(args[1]) still not processed after 60 minutes")

case "attach":
    guard args.count == 3 else { fail("usage: attach <version> <build-number>") }
    let (versionString, number) = (args[1], args[2])
    guard let b = build(number), b.state == "VALID" else { fail("build \(number) isn't processed yet") }
    let versions = call("GET", "/v1/apps/\(appID)/appStoreVersions?filter[platform]=MAC_OS&limit=10")["data"] as? [[String: Any]] ?? []
    let editable: Set<String> = ["PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"]
    guard let v = versions.first(where: { editable.contains(($0["attributes"] as? [String: Any])?["appStoreState"] as? String ?? "") }),
          let vid = v["id"] as? String else { fail("no macOS version open for editing") }
    let was = (v["attributes"] as? [String: Any])?["versionString"] as? String ?? "?"
    if was != versionString {
        _ = call("PATCH", "/v1/appStoreVersions/\(vid)",
                 ["data": ["type": "appStoreVersions", "id": vid, "attributes": ["versionString": versionString]]])
    }
    _ = call("PATCH", "/v1/appStoreVersions/\(vid)/relationships/build", ["data": ["type": "builds", "id": b.id]])
    print("macOS version \(was) → \(versionString), build \(number) attached")

case "show":
    let r = call("GET", "/v1/apps/\(appID)/appStoreVersions?filter[platform]=MAC_OS&include=build&limit=5")
    let builds = Dictionary(uniqueKeysWithValues: ((r["included"] as? [[String: Any]]) ?? [])
        .compactMap { b -> (String, String)? in
            guard let id = b["id"] as? String, let v = (b["attributes"] as? [String: Any])?["version"] as? String else { return nil }
            return (id, v)
        })
    for v in r["data"] as? [[String: Any]] ?? [] {
        let a = v["attributes"] as? [String: Any] ?? [:]
        let bid = ((v["relationships"] as? [String: Any])?["build"] as? [String: Any])?["data"] as? [String: Any]
        print("\(a["versionString"] ?? "?")  \(a["appStoreState"] ?? "?")  build \(bid.flatMap { builds[$0["id"] as? String ?? ""] } ?? "none")  release \(a["releaseType"] ?? "?")")
    }

case "review-details":
    // Which App Review contact fields are filled in (names of the empty ones only; values aren't printed).
    let versions = call("GET", "/v1/apps/\(appID)/appStoreVersions?filter[platform]=MAC_OS&filter[appStoreState]=PREPARE_FOR_SUBMISSION&limit=1")["data"] as? [[String: Any]] ?? []
    guard let vid = versions.first?["id"] as? String else { fail("no macOS version being prepared") }
    let d = call("GET", "/v1/appStoreVersions/\(vid)/appStoreReviewDetail")["data"] as? [String: Any]
    let a = d?["attributes"] as? [String: Any] ?? [:]
    let fields = ["contactFirstName", "contactLastName", "contactPhone", "contactEmail"]
    let empty = fields.filter { (a[$0] as? String ?? "").isEmpty }
    print(empty.isEmpty ? "contact details: all filled" : "contact details missing: " + empty.joined(separator: ", "))
    print("sign-in required: \(a["demoAccountRequired"] as? Bool ?? false)")

case "icon":
    // Download the app icon App Store Connect extracted from a build: icon <build-number> <out.png>
    guard args.count == 3, let b = build(args[1]) else { fail("usage: icon <build-number> <out.png>") }
    let a = (call("GET", "/v1/builds/\(b.id)")["data"] as? [String: Any])?["attributes"] as? [String: Any]
    guard let t = a?["iconAssetToken"] as? [String: Any], let tmpl = t["templateUrl"] as? String else { fail("no icon on build \(args[1])") }
    let url = URL(string: tmpl.replacingOccurrences(of: "{w}", with: "512").replacingOccurrences(of: "{h}", with: "512")
        .replacingOccurrences(of: "{f}", with: "png"))!
    guard let d = try? Data(contentsOf: url) else { fail("couldn't download the icon") }
    try! d.write(to: URL(fileURLWithPath: args[2]))
    print("\(b.version) (\(args[1])) icon → \(args[2])")

case "submissions":
    // Review submissions for macOS and their states.
    let r = call("GET", "/v1/reviewSubmissions?filter[app]=\(appID)&filter[platform]=MAC_OS&limit=10")
    for s in r["data"] as? [[String: Any]] ?? [] {
        let a = s["attributes"] as? [String: Any] ?? [:]
        print("\(s["id"] ?? "?")  \(a["state"] ?? "?")  submitted \(a["submittedDate"] ?? "-")")
    }

case "withdraw":
    // Take the version out of the review queue (it becomes editable again; resubmit with `submit`).
    let r = call("GET", "/v1/reviewSubmissions?filter[app]=\(appID)&filter[platform]=MAC_OS&filter[state]=WAITING_FOR_REVIEW,IN_REVIEW,UNRESOLVED_ISSUES&limit=5")
    guard let s = (r["data"] as? [[String: Any]])?.first, let sid = s["id"] as? String else { fail("nothing in review to withdraw") }
    _ = call("PATCH", "/v1/reviewSubmissions/\(sid)", ["data": ["type": "reviewSubmissions", "id": sid, "attributes": ["canceled": true]]])
    print("withdrew review submission \(sid)")

case "submit":
    // Submit the macOS version being prepared for App Review.
    let versions = call("GET", "/v1/apps/\(appID)/appStoreVersions?filter[platform]=MAC_OS&limit=10")["data"] as? [[String: Any]] ?? []
    let editable: Set<String> = ["PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"]
    guard let v = versions.first(where: { editable.contains(($0["attributes"] as? [String: Any])?["appStoreState"] as? String ?? "") }),
          let vid = v["id"] as? String else { fail("no macOS version ready to submit") }
    let sub = call("POST", "/v1/reviewSubmissions", ["data": ["type": "reviewSubmissions", "attributes": ["platform": "MAC_OS"],
        "relationships": ["app": ["data": ["type": "apps", "id": appID]]]]])
    guard let sid = (sub["data"] as? [String: Any])?["id"] as? String else { fail("couldn't create a review submission") }
    _ = call("POST", "/v1/reviewSubmissionItems", ["data": ["type": "reviewSubmissionItems", "relationships": [
        "reviewSubmission": ["data": ["type": "reviewSubmissions", "id": sid]],
        "appStoreVersion": ["data": ["type": "appStoreVersions", "id": vid]]]]])
    _ = call("PATCH", "/v1/reviewSubmissions/\(sid)", ["data": ["type": "reviewSubmissions", "id": sid, "attributes": ["submitted": true]]])
    print("submitted macOS \((v["attributes"] as? [String: Any])?["versionString"] ?? "?") for review (\(sid))")

default:
    fail("usage: swift scripts/asc.swift build|wait|show|attach|review-details|submissions|withdraw|submit …")
}
