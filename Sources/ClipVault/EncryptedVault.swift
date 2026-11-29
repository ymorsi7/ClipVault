import Foundation
import CryptoKit

/// Permanent append-only encrypted archive. Clear never touches this file.
final class EncryptedVault {
    private let queue = DispatchQueue(label: "com.clipvault.vault", qos: .utility)
    private var key: SymmetricKey?
    private var cached: [VaultEntry] = []
    private var cacheLoaded = false

    var isUnlocked: Bool { key != nil }

    func unlock(with key: SymmetricKey) {
        queue.sync {
            self.key = key
            self.cacheLoaded = false
            self.cached = []
        }
    }

    func lock() {
        queue.sync {
            self.key = nil
            self.cached = []
            self.cacheLoaded = false
        }
    }

    func append(_ item: ClipboardItem) throws {
        try queue.sync {
            guard let key else { throw CryptoError.notUnlocked }
            try Paths.ensureDirectories()

            let entry = VaultEntry(
                id: item.id,
                text: item.text,
                createdAt: item.createdAt,
                contentHash: item.contentHash
            )
            let json = try JSONEncoder().encode(entry)
            let sealed = try CryptoBox.seal(json, with: key)

            // Length-prefixed records for append-only log
            var record = Data()
            var length = UInt32(sealed.count).bigEndian
            record.append(Data(bytes: &length, count: 4))
            record.append(sealed)

            if !FileManager.default.fileExists(atPath: Paths.vaultFile.path) {
                FileManager.default.createFile(atPath: Paths.vaultFile.path, contents: nil)
                try FileManager.default.setAttributes(
                    [.posixPermissions: 0o600],
                    ofItemAtPath: Paths.vaultFile.path
                )
            }

            let handle = try FileHandle(forWritingTo: Paths.vaultFile)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: record)

            if cacheLoaded {
                cached.append(entry)
            }
        }
    }

    func loadAll() throws -> [VaultEntry] {
        try queue.sync {
            guard let key else { throw CryptoError.notUnlocked }
            if cacheLoaded { return cached }

            guard FileManager.default.fileExists(atPath: Paths.vaultFile.path) else {
                cacheLoaded = true
                cached = []
                return []
            }

            let data = try Data(contentsOf: Paths.vaultFile)
            var entries: [VaultEntry] = []
            var offset = 0
            while offset + 4 <= data.count {
                let length: UInt32 = data.subdata(in: offset..<(offset + 4)).withUnsafeBytes {
                    UInt32(bigEndian: $0.load(as: UInt32.self))
                }
                offset += 4
                let end = offset + Int(length)
                guard end <= data.count else { throw CryptoError.corruptData }
                let blob = data.subdata(in: offset..<end)
                offset = end
                let plain = try CryptoBox.open(blob, with: key)
                let entry = try JSONDecoder().decode(VaultEntry.self, from: plain)
                entries.append(entry)
            }

            cached = entries
            cacheLoaded = true
            return entries
        }
    }

    func search(_ query: String, limit: Int = 500) throws -> [VaultEntry] {
        let all = try loadAll()
        guard !query.isEmpty else {
            return Array(all.suffix(limit).reversed())
        }
        let q = query.lowercased()
        return Array(
            all.reversed()
                .filter { $0.text.lowercased().contains(q) }
                .prefix(limit)
        )
    }
}

/// Encrypted on-disk store for the visible top-100 ring.
final class HistoryDisk {
    private let queue = DispatchQueue(label: "com.clipvault.history")

    func save(_ items: [ClipboardItem], key: SymmetricKey) throws {
        try queue.sync {
            try Paths.ensureDirectories()
            let json = try JSONEncoder().encode(items)
            let sealed = try CryptoBox.seal(json, with: key)
            try sealed.write(to: Paths.historyFile, options: [.atomic])
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o600],
                ofItemAtPath: Paths.historyFile.path
            )
        }
    }

    func load(key: SymmetricKey) throws -> [ClipboardItem] {
        try queue.sync {
            guard FileManager.default.fileExists(atPath: Paths.historyFile.path) else {
                return []
            }
            let sealed = try Data(contentsOf: Paths.historyFile)
            let plain = try CryptoBox.open(sealed, with: key)
            return try JSONDecoder().decode([ClipboardItem].self, from: plain)
        }
    }

    func wipe() {
        queue.sync {
            try? FileManager.default.removeItem(at: Paths.historyFile)
        }
    }
}
