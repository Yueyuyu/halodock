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

*Left: Codex expanded bubble (dual rings, speed sparkline, context & cache hit). Right: Antigravity expanded bubble (model-group pin, outer-rail speed & reorder controls).*

<br>

<img src="docs/images/pulse-living-states-en-v1.2.2.svg" width="820" alt="Pulse Companion Living Brand Marks 6 Real-Time States">

*Living Brand Marks in 6 real-time states: Idle, Working (speed-coupled), Thinking, Attention (bounce + outer amber dot), Celebrating, and Spent.*

</div>

---

## Highlights

| Feature | Summary |
| :--- | :--- |
| **Living Brand Marks** | Keeps all 9 authentic brand icons unmistakable, animating with `tok/s` and task state (gentle bounce + outer amber dot when attention is needed); one-click toggle. |
| **Floating Rail & Reorder** | Sleek 64px vertical pill with hover bubbles, edge docking, pagination, and `0.35s` long-press vertical drag-to-reorder. |
| **Dual Quota Rings** | Concentric `5h + weekly` rings for multi-window plans and crisp single rings for Pro/Grok; Antigravity auto-tracks the lowest model group with optional pinning. |
| **Live `tok/s` Telemetry** | Compact generation speed right on the rail, plus average/peak sparkline, context occupancy, and cache hit ratio inside the bubble. |
| **9-App Parity** | Automatically shows open windows across Codex, Antigravity, Cursor, Claude, Grok Bot, ZCode, Kimi, Doubao Work, and WorkBuddy on Windows & macOS. |
| **100% Read-Only** | Zero injection, zero chat reading, zero quota spend; locally sealed opt-in tokens with no repetitive macOS Keychain password prompts. |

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

1. **Open your AI desktop app**: Launch Codex, Antigravity, Cursor, Claude, or Grok Bot and its brand ring appears automatically.
2. **Hover for details**: Inspect dual-window quotas, pin an Antigravity model group, check speed sparklines, or toggle **Auto-Dock** and **Icon Motion**.
3. **Drag to reorder**: Long-press any icon for `0.35s` to drag vertically, or click `↑ / ↓` in the bubble header.
4. **Opt-in authorization**: Third-party quotas are strictly opt-in via official login or `agy CLI`, and can be revoked anytime.

---

## Read-Only & Privacy Guarantees

- **Zero injection**: Never alters any host app bundle, storage, or running process.
- **No content reading**: Parses only numeric counters and timestamps — never chat text or code.
- **Zero quota spend**: All queries are strictly read-only and never trigger model inference.
- **Local encrypted storage**: Opt-in tokens stay locally sealed (Windows DPAPI / macOS AES-GCM) and are never uploaded.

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
