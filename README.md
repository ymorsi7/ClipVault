# ClipVault

A local-only macOS clipboard manager — Flycut-style top 100 history, but it stays running and **never loses** what you copy.

## What it does

- Lives in the **menu bar** (no Dock icon) and stays alive via LaunchAgent
- Shows your **last 100** clipboard items (⌘⇧V to open)
- Click an item to paste it
- **Clear** only wipes the visible top 100
- **Everything you ever copy** is appended to a hidden, **AES-256-GCM encrypted** vault on this Mac
- Browse / search the permanent archive anytime from the **Vault** button
- 100% local — no network, no cloud, no analytics

## Security

| Piece | Detail |
|--------|--------|
| Encryption | AES-256-GCM (CryptoKit) |
| Key derivation | PBKDF2-HMAC-SHA256, 600k iterations |
| Key storage | macOS Keychain, `WhenUnlockedThisDeviceOnly` |
| Vault path | `~/Library/Application Support/.ClipVault/.vault.dat` (mode `0600`) |
| Folder | mode `0700`, hidden (dot-prefixed) |

Clear never touches `.vault.dat`. Lock removes the key from Keychain and memory.

## Install

```bash
cd ClipVault
chmod +x scripts/*.sh
./scripts/install.sh
```

Or build only:

```bash
./scripts/build.sh
open dist/ClipVault.app
```

On first launch, create a passphrase (≥ 8 characters). Grant **Accessibility** when prompted so Paste (⌘V simulation) works.

## Usage

| Action | How |
|--------|-----|
| Open history | Click menu bar icon or **⌘⇧V** |
| Paste item | Click it |
| Clear top 100 | **Clear** (vault kept) |
| Search forever-history | **Vault** |
| Lock | **Lock** (monitoring pauses) |

## Uninstall

```bash
launchctl unload ~/Library/LaunchAgents/com.clipvault.local.plist 2>/dev/null
rm -f ~/Library/LaunchAgents/com.clipvault.local.plist
rm -rf /Applications/ClipVault.app
# Optional — deletes encrypted archive forever:
# rm -rf ~/Library/Application\ Support/.ClipVault
```

## Requirements

- macOS 13+
- Xcode Command Line Tools / Swift 5.9+
