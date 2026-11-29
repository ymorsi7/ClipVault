import SwiftUI

struct ClipboardPanelView: View {
    @EnvironmentObject private var store: ClipboardStore
    @State private var passphrase = ""
    @State private var confirm = ""
    @State private var errorText: String?
    @State private var confirmClear = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if store.needsSetup {
                setupView
            } else if store.needsUnlock || !store.isUnlocked {
                unlockView
            } else if store.showingVault {
                vaultBrowser
            } else {
                historyList
            }
            Divider()
            footer
        }
        .frame(width: 380, height: 520)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var header: some View {
        HStack {
            Image(systemName: "lock.shield.fill")
                .foregroundStyle(.secondary)
            Text("ClipVault")
                .font(.headline)
            Spacer()
            if store.isUnlocked {
                Text("\(store.items.count)/100")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var setupView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Create your local vault")
                .font(.title3.weight(.semibold))
            Text("Choose a passphrase. Everything you copy is encrypted with AES-256-GCM and stays on this Mac. Nothing is uploaded.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            SecureField("Passphrase (min 8 chars)", text: $passphrase)
                .textFieldStyle(.roundedBorder)
            SecureField("Confirm passphrase", text: $confirm)
                .textFieldStyle(.roundedBorder)

            if let errorText {
                Text(errorText).font(.caption).foregroundStyle(.red)
            }

            Button("Create encrypted vault") {
                errorText = nil
                guard passphrase == confirm else {
                    errorText = "Passphrases do not match."
                    return
                }
                do {
                    try store.setupPassphrase(passphrase)
                    passphrase = ""
                    confirm = ""
                } catch {
                    errorText = error.localizedDescription
                }
            }
            .keyboardShortcut(.defaultAction)
            .disabled(passphrase.count < 8)

            Spacer()
        }
        .padding(16)
    }

    private var unlockView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Unlock ClipVault")
                .font(.title3.weight(.semibold))
            Text("Enter your vault passphrase. The key stays in the macOS Keychain (this device only) until you lock.")
                .font(.callout)
                .foregroundStyle(.secondary)

            SecureField("Passphrase", text: $passphrase)
                .textFieldStyle(.roundedBorder)

            if let errorText {
                Text(errorText).font(.caption).foregroundStyle(.red)
            }

            Button("Unlock") {
                errorText = nil
                do {
                    try store.unlock(passphrase: passphrase)
                    passphrase = ""
                } catch {
                    errorText = error.localizedDescription
                }
            }
            .keyboardShortcut(.defaultAction)

            Spacer()
        }
        .padding(16)
    }

    private var historyList: some View {
        Group {
            if store.items.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "doc.on.clipboard")
                        .font(.largeTitle)
                        .foregroundStyle(.tertiary)
                    Text("Copy something — it will appear here.")
                        .foregroundStyle(.secondary)
                    Text("⌘⇧V opens this panel anytime.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Spacer()
                }
            } else {
                List {
                    ForEach(Array(store.items.enumerated()), id: \.element.id) { index, item in
                        Button {
                            store.copyToClipboard(item, paste: true)
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Text("\(index + 1)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 22, alignment: .trailing)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.preview)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                    Text(item.createdAt, style: .time)
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Copy") { store.copyToClipboard(item, paste: false) }
                            Button("Paste") { store.copyToClipboard(item, paste: true) }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private var vaultBrowser: some View {
        VStack(spacing: 0) {
            HStack {
                TextField("Search full archive…", text: $store.vaultQuery)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { store.searchVault() }
                Button("Search") { store.searchVault() }
            }
            .padding(10)

            Text("Permanent archive — Clear never deletes these. \(store.vaultCount()) saved.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)

            List {
                ForEach(store.vaultResults) { entry in
                    Button {
                        let item = ClipboardItem(
                            id: entry.id,
                            text: entry.text,
                            createdAt: entry.createdAt,
                            contentHash: entry.contentHash
                        )
                        store.copyToClipboard(item, paste: false)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.text.replacingOccurrences(of: "\n", with: " "))
                                .lineLimit(3)
                                .multilineTextAlignment(.leading)
                            Text(entry.createdAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .listStyle(.plain)
        }
    }

    private var footer: some View {
        VStack(spacing: 6) {
            if let msg = store.statusMessage {
                Text(msg)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 8) {
                if store.isUnlocked {
                    if store.showingVault {
                        Button("History") { store.showingVault = false }
                    } else {
                        Button("Vault") { store.openVaultBrowser() }
                        Button("Clear") { confirmClear = true }
                            .help("Clears the top 100 only. Full archive stays encrypted.")
                    }
                    Button("Lock") { store.lockVault() }
                }
                Spacer()
                Button("Quit") {
                    NSApp.terminate(nil)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .alert("Clear visible history?", isPresented: $confirmClear) {
            Button("Cancel", role: .cancel) {}
            Button("Clear top 100", role: .destructive) {
                store.clearVisibleHistory()
            }
        } message: {
            Text("This only clears the menu list. Everything you have ever copied remains in the encrypted vault.")
        }
    }
}
