<div align="center">

<img src="assets/icons/upstream/pulse-icon.svg" width="84" height="84" alt="Pulse Companion">

# Pulse Companion

**A lightweight, 100% read-only floating desktop companion for AI coding assistants**

Track remaining quotas, live & last-turn output speed (`tok/s`), context window occupancy, and cache hit ratio at a glance — plus non-intrusive Codex task notifications with one-click deep links back to your thread.

[简体中文](README.md) | **English**

[![Release](https://img.shields.io/badge/release-v1.2.2-00E68C?style=flat-square)](https://github.com/Yueyuyu/pulse-companion/releases/tag/v1.2.2)
[![Windows](https://img.shields.io/badge/Windows-10%2F11%20x64-0078D6?style=flat-square&logo=windows&logoColor=white)](#download--install)
[![macOS](https://img.shields.io/badge/macOS-13%2B%20Universal-000000?style=flat-square&logo=apple&logoColor=white)](#download--install)
[![Read-Only](https://img.shields.io/badge/data%20access-100%25%20read--only-2ea44f?style=flat-square)](#read-only--privacy-guarantees)
[![License](https://img.shields.io/badge/license-MIT-blue?style=flat-square)](LICENSE)

[Download & Install](#download--install) | [Highlights](#highlights) | [Supported Apps](#supported-apps) | [Quick Start](#quick-start) | [Build from Source](#build-from-source)

<br>

<img src="docs/images/pulse-desktop-showcase-v1.2.1.png" width="820" alt="Pulse Companion floating rail, dual concentric quota rings, and expanded tok/s telemetry">

*Left: Codex expanded bubble (auto-detected 5h + weekly dual rings for Plus, step `tok/s` sparkline, context usage & cache hit). Right: Antigravity expanded bubble (blue-dominant icon, auto/pinned model groups, compact `166 tok/s`, and header reorder controls).*

</div>

---

## Highlights

- **Original Living Brand Marks & 6-State Motion (Windows + macOS, 100% MIT Original)**
  Preserves instant brand recognition across all 9 providers (including Claude's warm terracotta `#E07A5F` and Antigravity's blue-dominant multi-radial arch) while animating each icon around its native geometry: **Codex knot speed-coupled rotation, Antigravity zero-G hover & lift sparks, Grok diagonal orbital comet, and Claude sunburst spin**. Clearly differentiates **idle, working (`tok/s` velocity-coupled), thinking (3 white dots), attention (macOS Dock gentle bounce + outer-rim 2 o'clock amber dot `#FFC226`), celebrating (2.6s transient micro-stars), and spent** — with Reduce Motion compliance, zero-CPU sleep when docked/offline, and a persistent **Icon Motion** toggle in the bubble and menus.
- **Unified Pure-Black Floating Rail & Drag-to-Reorder (Windows + macOS)**
  A sleek 64px vertical floating rail with hover-to-expand bubbles, edge docking (auto-dock off by default; manual dock always available), pin-to-keep-open toggle, 3-per-page pagination, and click-through transparent regions. **Long-press any app icon for `0.35s`** to drag and reorder apps vertically (normal drags still move the floating window with zero conflict; `↑ / ↓` buttons in the bubble header provide one-click fallback).
- **Dual Concentric Quota Rings (5h + Weekly) & Auto Model-Group Focus**
  Apps with both short and long quota windows (Antigravity `5h + weekly`, Codex Plus `5h + weekly`, Claude `5h + weekly`, Cursor `Auto + API`) automatically render **concentric outer + inner rings** with clear two-line labels (`5h 78%` / `周 89%`), while single-window plans (Codex Pro, Grok Bot) stay crisp single-ring. Antigravity automatically surfaces whichever model group (`Gemini` or `Claude and GPT`) has the lowest remaining headroom, with one-click pinning in the expanded bubble.
- **Full-Unit Outer-Rail `tok/s` + Expandable Context & Cache Telemetry**
  Shows a compact green generation speed line with the full `tok/s` unit (`66.2 tok/s` under 100, cleanly rounded `166 tok/s` at `>=100` to keep generous side margins on the 64px pill; full decimals always shown in the bubble) — retaining the **most recent conversation's speed** even while idle.
- **Full 9-App Parity Across Windows & macOS**
  Dynamically shows only currently open desktop apps across **Codex, Cursor, Claude, Grok Bot, Antigravity, ZCode, Kimi, Doubao Work, and WorkBuddy**.
- **Strictly Read-Only, Zero Injection, Zero Password Prompts**
  Never modifies or injects into host apps, never reads chat/prompt text, and never consumes model quota. Opt-in web tokens are sealed locally with Windows DPAPI or macOS user-private (`0700`/`0600`) `CryptoKit` AES-GCM storage so ad-hoc macOS upgrades never trigger repetitive Keychain password dialogs.

---

## Download & Install

Grab the installer for your platform from the **[v1.2.2 Release](https://github.com/Yueyuyu/pulse-companion/releases/tag/v1.2.2)** (earlier `v1.2.1`, `v1.2.0`, `v1.2.0-rc.1`, and `v1.1.0` releases remain archived). GitHub's auto-generated `Source code (zip)` is not an installer.

| Platform | Package | Requirements | Where It Lives |
| :--- | :--- | :--- | :--- |
| **Windows** | [Pulse-Companion-1.2.2-Windows-x64-Setup.exe](https://github.com/Yueyuyu/pulse-companion/releases/download/v1.2.2/Pulse-Companion-1.2.2-Windows-x64-Setup.exe) | Windows 10 / 11 x64 (Evergreen WebView2) | Floating desktop rail & system tray |
| **macOS** | [Pulse-Companion-1.2.2-macOS-universal.dmg](https://github.com/Yueyuyu/pulse-companion/releases/download/v1.2.2/Pulse-Companion-1.2.2-macOS-universal.dmg) | macOS 13+ (Apple Silicon & Intel Universal) | Native floating rail & menu bar |
| **Checksums** | [SHA256SUMS.txt](https://github.com/Yueyuyu/pulse-companion/releases/download/v1.2.2/SHA256SUMS.txt) | Windows & macOS | SHA-256 manifest from the same CI run |

<details>
<summary><strong>Installation notes & code signing notice</strong></summary>

- **Windows**: Run `Setup.exe` for a per-user installation (no admin rights, Git, or Node.js required). Public releases ship with official brand icons only.
- **macOS**: Open the DMG, drag **Pulse Companion.app** into **Applications**, eject the disk image, and launch from **Applications**. It is a native Swift/AppKit app built in this repository.
- **Signing status**: The Windows installer is currently unsigned (no Authenticode certificate), and the macOS app uses ad-hoc signing only (no Apple Developer ID or notarization). Verify the 64-character hash against [SHA256SUMS.txt](https://github.com/Yueyuyu/pulse-companion/releases/download/v1.2.2/SHA256SUMS.txt) before running. See [docs/install.md](docs/install.md) for verification, upgrade, and uninstall instructions.

</details>

---

## Supported Apps

Both Windows and macOS public builds now share the exact same 9-app roster and transparent capability boundaries:

| Application | Windows | macOS | Quota Source | `tok/s` & Context Telemetry | Tasks, Watchlist & Alerts |
| :--- | :---: | :---: | :--- | :---: | :---: |
| **Codex** | Full | Full | Local read-only App Server RPC | Live & last-turn | Full + thread deep links |
| **Antigravity** | Full | Full | Official `agy CLI` (`>= 1.1.11`) `/usage` | Local numeric `gen_metadata` | Not yet wired |
| **Cursor** | Quota | Quota | Opt-in official web PKCE login | No data source | Not yet wired |
| **Claude** | Quota | Quota | Opt-in official OAuth (`user:profile` only) | No data source | Not yet wired |
| **Grok Bot** | Quota | Quota | Opt-in Cursor official web account | No data source | Not yet wired |
| **ZCode / Kimi / Doubao Work / WorkBuddy** | Presence | Presence | Quota not yet integrated | No data source | Not yet wired |

> Missing or unauthorized quotas are always shown honestly as `—` / unavailable — never fabricated with placeholder percentages or synthetic speeds. See [docs/account-authorization.md](docs/account-authorization.md) for full details.

---

## Quick Start

1. **Launch your AI desktop app**: Open Codex, Antigravity, Cursor, Claude, or Grok Bot. Pulse Companion detects open desktop windows automatically.
2. **Monitor dual-window quotas & full-unit speed**: Multi-window apps display concentric outer/inner rings with two-line percentages (`5h` + weekly), while single-window apps stay single-ring; Codex and Antigravity show compact green `tok/s` right underneath (`166 tok/s` for `>=100`, `66.2 tok/s` under 100).
3. **Drag to reorder & hover for details**: **Long-press any icon for `0.35s`** to reorder apps vertically without conflicting with window dragging, or use the header `↑ / ↓` buttons. Hover any ring to inspect all quota groups (and pin a preferred Antigravity group), refresh, dock, or star up to 5 Codex tasks.
4. **Opt-in web authorization**: Public builds never extract credentials from third-party apps. Authorize Cursor, Claude, or Grok Bot via official web login whenever you choose, or click **Stop Reading** at any time to revoke and wipe local storage.

---

## Read-Only & Privacy Guarantees

- **Zero modification or injection**: Never alters Codex or any third-party application bundle, storage, or running process.
- **No prompt or chat reading**: Telemetry parses only numeric counters and timestamps from local read-only rollout tails and Antigravity `gen_metadata` records.
- **Isolated credential storage**: Opt-in web tokens are sealed locally with Windows DPAPI or macOS user-private (`0700`/`0600`) `CryptoKit` AES-GCM files (no repetitive macOS Keychain password prompts) using redirect-blocked HTTPS clients and strict host allowlists.
- **Zero quota consumption**: Polling and local telemetry never send model inference requests.

---

## Build from Source

```bash
# macOS: run core unit & read-only telemetry tests
bash macos/test.sh

# macOS: build and verify universal DMG (requires full Xcode)
bash macos/build-dmg.sh ./dist
```

```powershell
# Windows: build shared core & run offline checks
.\build.ps1
.\verify.ps1 -Development -Offline

# Windows: compile & self-test Pulse WebView2 host
.\scripts\test-pulse-host.ps1

# Windows: build clean public brand Setup EXE
.\release\windows\build-installer.ps1 -OutputDirectory .\dist
```

### Documentation

- [Installation, Verification & Uninstall (ZH)](docs/install.md) | [Account Authorization & Boundaries (ZH)](docs/account-authorization.md) | [Changelog](CHANGELOG.md)
- [Architecture (ZH)](docs/architecture.md) | [Troubleshooting (ZH)](docs/troubleshooting.md) | [CI & Release Process](.github/CI.md)

---

## Credits & License

Pulse Companion (formerly Codex Desktop Companion) is an independent open-source project released under the [MIT License](LICENSE). It is not an official release of OpenAI, Anthropic, Cursor, Google, or [upstream Pulse](https://github.com/qunqin24/Pulse). The desktop visual language comes from [UI Design Lab](https://github.com/Yueyuyu/ui-design-lab/tree/051ff68cabfd52b3757429b0dd13d5aa7e8e0a9e/systems/pulse-desktop); third-party brand icons and license notices are documented in `docs/licenses/` and [UPSTREAM.md](https://github.com/Yueyuyu/ui-design-lab/blob/051ff68cabfd52b3757429b0dd13d5aa7e8e0a9e/systems/pulse-desktop/UPSTREAM.md).
