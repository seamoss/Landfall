import Foundation

/// Pictures of things that shouldn't sit in an ordinary folder: payment cards, IDs, recovery keys. Judged from the
/// text Landfall recognizes on this Mac. Each needs the actual number or key as well as the words around it, so a
/// page that talks about passports, or a form asking for a card, isn't one.
public enum PrivateImage {
    /// What it shows, in words that are safe to log and put in a notification (never the text itself).
    public static func find(_ text: String) -> String? {
        let t = text.split(whereSeparator: \.isWhitespace).joined(separator: " ").replacingOccurrences(of: "’", with: "'")
        if showsCard(t) { return "a payment card's details" }
        if showsID(t) { return "an ID" }
        if showsSocialSecurity(t) { return "a Social Security number" }
        if showsRecovery(t) { return "a recovery key or backup codes" }
        return Classifier.secretInText(text, assignments: false) == nil ? nil : "a key or access token"
    }

    /// Numbers from payment companies' documentation, common in screenshots of work in progress.
    static let testCards: Set<String> = [
        "4242424242424242", "4111111111111111", "4000056655665556", "4012888888881881", "4000000000000002", "5555555555554444",
        "5105105105105100", "2223003122003222", "378282246310005", "371449635398431", "6011111111111117", "3056930009020004",
    ]

    static func showsCard(_ t: String) -> Bool {
        guard t.matches("(?i)\\b(card(holder)?('s)? (number|name|details)|cvv2?|cvc2?|security code|expir(y|es|ation)( date)?|valid (thru|through)|good thru)\\b") else { return false }
        return all("(?<![\\d-])[3-6]\\d{3}(?:[ -]?\\d{4}){3}(?![\\d-])|(?<![\\d-])3[47]\\d{2}[ -]?\\d{6}[ -]?\\d{5}(?![\\d-])", in: t).contains {
            let digits = $0.filter(\.isNumber)
            return luhn(digits) && !testCards.contains(digits)
        }
    }

    static func luhn(_ digits: String) -> Bool {
        let sum = digits.reversed().compactMap(\.wholeNumberValue).enumerated().reduce(0) { sum, d in
            let doubled = d.offset % 2 == 1 ? d.element * 2 : d.element
            return sum + (doubled > 9 ? doubled - 9 : doubled)
        }
        return sum > 0 && sum % 10 == 0
    }

    static let date = "\\b\\d{1,2}[/.-]\\d{1,2}[/.-]\\d{4}\\b|\\b\\d{1,2} (JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC)[A-Z]* \\d{4}\\b"

    static func showsID(_ t: String) -> Bool {
        if t.matches("P[<A-Z][A-Z]{3}[A-Z<]{3,}<<[A-Z<]{3,}") { return true }  // a passport's machine-readable line
        guard t.count <= 1500, t.matches("(?i)" + date) else { return false }
        func count(_ words: [String]) -> Int { words.filter { t.matches("\\b(\($0))\\b") }.count }
        // Printed in capitals on the card, which is also what sets it apart from a page about licenses.
        if t.matches("(?i)\\b(driver'?s?|operator'?s?) licen[cs]e\\b|\\bidentification card\\b"),
           count(["DOB", "EXP", "ISS", "CLASS", "SEX", "HGT", "WGT", "EYES", "HAIR", "END|ENB", "RESTR?|RESI", "DD", "4[abdABD]"]) >= 3 { return true }
        return t.matches("(?i)\\bpassport\\b")
            && ["surname", "given names?", "nationality", "date of birth", "place of birth", "date of (issue|expiry|expiration)"]
                .filter { t.matches("(?i)\\b\($0)\\b") }.count >= 3
    }

    static func showsSocialSecurity(_ t: String) -> Bool {
        t.matches("(?i)\\bsocial security\\b|\\bSSN\\b") && t.matches("(?<![\\d-])(?!000|666|9)\\d{3}-(?!00)\\d{2}-(?!0000)\\d{4}(?![\\d-])")
    }

    static func showsRecovery(_ t: String) -> Bool {
        if t.matches("(?i)\\brecovery key\\b"),
           all("(?<![A-Za-z0-9-])(?:[A-Z0-9]{4,6} ?[-–—] ?){3,}[A-Z0-9]{4,6}(?![A-Za-z0-9])", in: t).contains(where: { $0.contains(where: \.isNumber) }) { return true }
        if t.matches("(?i)\\b(backup|recovery|scratch) codes?\\b"),
           all("(?<![\\w-])(?:\\d{4}[ -]\\d{4}|\\d{8}|[a-zA-Z0-9]{4,5}-[a-zA-Z0-9]{4,5}|[a-f0-9]{8,10})(?![\\w-])", in: t)
            .filter({ $0.contains(where: \.isNumber) }).count >= 5 { return true }
        return t.matches("(?i)\\b(recovery|seed|secret) phrase\\b") && all("\\b\\d{1,2}[.):]? ?[a-z]{3,8}\\b", in: t).count >= 10
    }

    static func all(_ pattern: String, in t: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        return re.matches(in: t, range: NSRange(t.startIndex..., in: t)).compactMap { Range($0.range, in: t).map { String(t[$0]) } }
    }
}
