import Foundation
import CoreGraphics

struct ItemSave: Codable {
    var kind: String
    var x: CGFloat
    var y: CGFloat
    var amount: CGFloat
}

struct SaveState: Codable {
    var name: String
    var adoptedAt: Date
    var lastSeen: Date
    var needs: Needs
    var stats: Stats
    var items: [ItemSave]
    var personality: Personality?
    var coat: String? = nil
    var memories: [Memory]? = nil
}

/// Persistence Engine: eine kleine JSON-Datei unter
/// ~/Library/Application Support/Büsi/buesi.json
enum Persistence {
    static var url: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Büsi", isDirectory: true).appendingPathComponent("buesi.json")
    }

    static func load() -> SaveState? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(SaveState.self, from: data)
    }

    static func save(_ state: SaveState) {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? enc.encode(state) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
