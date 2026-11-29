import AppKit
import Combine
import CryptoKit
import Foundation

final class ClipboardStore: ObservableObject {
    static let shared = ClipboardStore()

    static let visibleLimit = 100
    private static let pollInterval: TimeInterval = 0.35

    @Published private(set) var items: [ClipboardItem] = []
    @Published private(set) var isUnlocked = false
    @Published private(set) var needsSetup = false
    @Published private(set) var needsUnlock = false
    @Published var statusMessage: String?
    @Published var vaultResults: [VaultEntry] = []
    @Published var showingVault = false
    @Published var vaultQuery = ""

    private let pasteboard = NSPasteboard.general
    private var lastChangeCount: Int = -1
    private var lastHash: String?
    private var timer: Timer?
    private var key: SymmetricKey?
    private let vault = EncryptedVault()
    private let historyDisk = HistoryDisk()
    private var meta: VaultMeta?

    private init() {}

    func bootstrap() {
        do {
            try Paths.ensureDirectories()
            if FileManager.default.fileExists(atPath: Paths.metaFile.path) {
                let data = try Data(contentsOf: Paths.metaFile)
                meta = try JSONDecoder().decode(VaultMeta.self, from: data)
                if let cached = CryptoBox.loadKeyFromKeychain(),
                   let meta,
                   CryptoBox.verify(key: cached, verifier: meta.verifier) {
                    unlockSession(with: cached)
                } else {
                    needsUnlock = true
                }
            } else {
                needsSetup = true
            }
        } catch {
            statusMessage = "Setup error: \(error.localizedDescription)"
            needsSetup = true
        }
    }

    func setupPassphrase(_ passphrase: String) throws {
        guard passphrase.count >= 8 else {
            throw SetupError.tooShort
        }
        try Paths.ensureDirectories()
        let salt = CryptoBox.randomSalt()
        let key = try CryptoBox.deriveKey(passphrase: passphrase, salt: salt)
        let verifier = try CryptoBox.makeVerifier(key: key)
        let meta = VaultMeta(
            version: 1,
            salt: salt,
            verifier: verifier,
            iterations: CryptoBox.iterations
        )
        let encoded = try JSONEncoder().encode(meta)
        try encoded.write(to: Paths.metaFile, options: [.atomic])
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o600],
            ofItemAtPath: Paths.metaFile.path
        )
        try CryptoBox.saveKeyToKeychain(key)
        self.meta = meta
        unlockSession(with: key)
        needsSetup = false
        statusMessage = "Vault created. Your archive is encrypted on this Mac only."
    }

    func unlock(passphrase: String) throws {
        guard let meta else { throw CryptoError.corruptData }
        let key = try CryptoBox.deriveKey(
            passphrase: passphrase,
            salt: meta.salt,
            iterations: meta.iterations
        )
        guard CryptoBox.verify(key: key, verifier: meta.verifier) else {
            throw CryptoError.invalidPassword
        }
        try CryptoBox.saveKeyToKeychain(key)
        unlockSession(with: key)
        needsUnlock = false
        statusMessage = "Unlocked."
    }

    func lockVault() {
        key = nil
        isUnlocked = false
        needsUnlock = true
        items = []
        vault.lock()
        CryptoBox.clearKeychain()
        statusMessage = "Locked. Clipboard monitoring paused until unlock."
        stopMonitoring()
    }

    private func unlockSession(with key: SymmetricKey) {
        self.key = key
        vault.unlock(with: key)
        isUnlocked = true
        needsUnlock = false
        needsSetup = false
        if let loaded = try? historyDisk.load(key: key) {
            items = Array(loaded.prefix(Self.visibleLimit))
            lastHash = items.first?.contentHash
        }
        startMonitoring()
    }

    func startMonitoring() {
        guard isUnlocked, timer == nil else { return }
        lastChangeCount = pasteboard.changeCount
        timer = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            self?.pollPasteboard()
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    func stopMonitoring() {
        timer?.invalidate()
        timer = nil
    }

    func refreshForUI() {
        objectWillChange.send()
    }

    private func pollPasteboard() {
        guard isUnlocked else { return }
        let count = pasteboard.changeCount
        guard count != lastChangeCount else { return }
        lastChangeCount = count

        guard let text = pasteboard.string(forType: .string)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else { return }

        let hash = ClipboardItem.hash(text)
        guard hash != lastHash else { return }
        lastHash = hash

        let item = ClipboardItem(text: text, contentHash: hash)
        ingest(item)
    }

    private func ingest(_ item: ClipboardItem) {
        items.removeAll { $0.contentHash == item.contentHash }
        items.insert(item, at: 0)
        if items.count > Self.visibleLimit {
            items = Array(items.prefix(Self.visibleLimit))
        }
        persistHistory()
        do {
            try vault.append(item)
        } catch {
            statusMessage = "Vault write failed: \(error.localizedDescription)"
        }
    }

    private func persistHistory() {
        guard let key else { return }
        try? historyDisk.save(items, key: key)
    }

    /// Clears the visible top-100 only. Permanent vault is untouched.
    func clearVisibleHistory() {
        items = []
        lastHash = nil
        historyDisk.wipe()
        statusMessage = "Cleared visible history. Full archive is still locked in your vault."
    }

    func copyToClipboard(_ item: ClipboardItem, paste: Bool) {
        pasteboard.clearContents()
        pasteboard.setString(item.text, forType: .string)
        lastChangeCount = pasteboard.changeCount
        lastHash = item.contentHash
        // Move to top of visible list
        items.removeAll { $0.id == item.id }
        items.insert(item, at: 0)
        persistHistory()
        if paste {
            PasteHelper.paste()
        }
    }

    func openVaultBrowser() {
        showingVault = true
        searchVault()
    }

    func searchVault() {
        guard isUnlocked else { return }
        do {
            vaultResults = try vault.search(vaultQuery)
        } catch {
            statusMessage = error.localizedDescription
            vaultResults = []
        }
    }

    func vaultCount() -> Int {
        (try? vault.loadAll().count) ?? 0
    }

    enum SetupError: LocalizedError {
        case tooShort
        var errorDescription: String? {
            "Passphrase must be at least 8 characters."
        }
    }
}
