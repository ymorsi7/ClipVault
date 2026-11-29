import Foundation

struct ClipboardItem: Identifiable, Codable, Equatable {
    let id: UUID
    let text: String
    let createdAt: Date
    let contentHash: String

    init(id: UUID = UUID(), text: String, createdAt: Date = Date(), contentHash: String? = nil) {
        self.id = id
        self.text = text
        self.createdAt = createdAt
        self.contentHash = contentHash ?? Self.hash(text)
    }

    var preview: String {
        let trimmed = text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count <= 120 { return trimmed }
        return String(trimmed.prefix(117)) + "…"
    }

    static func hash(_ text: String) -> String {
        var hasher = Hasher()
        hasher.combine(text)
        return String(hasher.finalize())
    }
}

struct VaultEntry: Identifiable, Codable, Equatable {
    let id: UUID
    let text: String
    let createdAt: Date
    let contentHash: String
}
