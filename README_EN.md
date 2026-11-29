<div align="center">

<img src="assets/icons/upstream/pulse-icon.svg" width="84" height="84" alt="Pulse Companion">

# Pulse Companion

**A lightweight, 100% read-only floating desktop companion for AI coding assistants**

Track remaining quotas, live & last-turn output speed (`tok/s`), context window occupancy, and cache hit ratio at a glance — plus non-intrusive Codex task notifications with one-click deep links back to your thread.

[简体中文](README.md) | **English**

[![Release](https://img.shields.io/badge/release-v1.2.0-00E68C?style=flat-square)](https://github.com/Yueyuyu/pulse-companion/releases/tag/v1.2.0)
[![Windows](https://img.shields.io/badge/Windows-10%2F11%20x64-0078D6?style=flat-square&logo=windows&logoColor=white)](#download--install)
[![macOS](https://img.shields.io/badge/macOS-13%2B%20Universal-000000?style=flat-square&logo=apple&logoColor=white)](#download--install)
[![Read-Only](https://img.shields.io/badge/data%20access-100%25%20read--only-2ea44f?style=flat-square)](#read-only--privacy-guarantees)
[![License](https://img.shields.io/badge/license-MIT-blue?style=flat-square)](LICENSE)

[Download & Install](#download--install) | [Highlights](#highlights) | [Supported Apps](#supported-apps) | [Quick Start](#quick-start) | [Build from Source](#build-from-source)

<br>

<img src="docs/images/pulse-desktop-showcase-v1.2.0.png" width="820" alt="Pulse Companion floating rail and expanded tok/s telemetry bubble">

*Left: Codex expanded bubble (weekly quota, single-step `tok/s`, sparkline, context usage & cache hit ratio). Right: Antigravity expanded bubble (multi-group quotas & `tok/s` telemetry).*

</div>

---

## Highlights

- **Unified Pure-Black Pulse Desktop Floating Rail (Windows + macOS)**
  A compact 64px vertical floating rail with hover-to-expand speech bubbles, edge docking (auto-dock off by default; manual dock always available), pin-to-keep-open toggle, automatic 3-per-page pagination when more than 3 apps are open, and click-through transparent regions.
- **Outer-Rail `tok/s` Speed + Expandable Context & Cache Telemetry**
  Displays a crisp green generation speed line (`63.0/s`, `148.2/s`) directly beneath each app's percentage on the outer rail — retaining the **most recent conversation's speed** even while idle. Expand any bubble to inspect step output tokens & duration, weighted average, peak speed, sparkline trend, context window usage, and cache hit ratio.
- **Full 9-App Parity Across Windows & macOS**
  Dynamically shows only currently open desktop apps across **Codex, Cursor, Claude, Grok Bot, Antigravity, ZCode, Kimi, Doubao Work, and WorkBuddy**. Closing an app hides its slot and pauses polling automatically.
- **Codex Task Watchlist & Notifications**
  Pin up to 5 favorite Codex threads, receive desktop notifications when a task finishes or needs approval/input, and click any row to jump straight back into Codex.
- **Strictly Read-Only, Zero Injection, Local-First**
  Never modifies or injects into host applications, never reads chat/prompt content or third-party credentials, and never consumes model quota while polling.

---

## Download & Install

Grab the installer for your platform from the **[v1.2.0 Release](https://github.com/Yueyuyu/pulse-companion/releases/tag/v1.2.0)** (earlier `v1.2.0-rc.1` and `v1.1.0` releases remain archived). GitHub's auto-generated `Source code (zip)` is not an installer.

| Platform | Package | Requirements | Where It Lives |
| :--- | :--- | :--- | :--- |
| **Windows** | [Pulse-Companion-1.2.0-Windows-x64-Setup.exe](https://github.com/Yueyuyu/pulse-companion/releases/download/v1.2.0/Pulse-Companion-1.2.0-Windows-x64-Setup.exe) | Windows 10 / 11 x64 (Evergreen WebView2) | Floating desktop rail & system tray |
| **macOS** | [Pulse-Companion-1.2.0-macOS-universal.dmg](https://github.com/Yueyuyu/pulse-companion/releases/download/v1.2.0/Pulse-Companion-1.2.0-macOS-universal.dmg) | macOS 13+ (Apple Silicon & Intel Universal) | Native floating rail & menu bar |
| **Checksums** | [SHA256SUMS.txt](https://github.com/Yueyuyu/pulse-companion/releases/download/v1.2.0/SHA256SUMS.txt) | Windows & macOS | SHA-256 manifest from the same CI run |

<details>
<summary><strong>Installation notes & code signing notice</strong></summary>

- **Windows**: Run `Setup.exe` for a per-user installation (no admin rights, Git, or Node.js required). Public releases ship with official brand icons only.
- **macOS**: Open the DMG, drag **Pulse Companion.app** into **Applications**, eject the disk image, and launch from **Applications**. It is a native Swift/AppKit app built in this repository.
- **Signing status**: The Windows installer is currently unsigned (no Authenticode certificate), and the macOS app uses ad-hoc signing only (no Apple Developer ID or notarization). Verify the 64-character hash against [SHA256SUMS.txt](https://github.com/Yueyuyu/pulse-companion/releases/download/v1.2.0/SHA256SUMS.txt) before running. See [docs/install.md](docs/install.md) for verification, upgrade, and uninstall instructions.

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
2. **Monitor quota & speed at a glance**: Quota rings dynamically shift tone (`>50%` green, `<=50%` amber, `<=25%` red, `0%` crimson), with green `xx.x/s` right underneath for Codex and Antigravity.
3. **Hover or pin for details**: Hover any ring to reveal the bubble panel for refreshing, edge docking, expanding full speed/context/cache metrics, or starring up to 5 Codex tasks. Click the top-right pin icon to lock the bubble open.
4. **Opt-in web authorization**: Public builds never extract credentials from third-party apps. Authorize Cursor, Claude, or Grok Bot via official web login whenever you choose, or click **Stop Reading** at any time to revoke and wipe local storage.

---

## Read-Only & Privacy Guarantees

- **Zero modification or injection**: Never alters Codex or any third-party application bundle, storage, or running process.
- **No prompt or chat reading**: Telemetry parses only numeric counters and timestamps from local read-only rollout tails and Antigravity `gen_metadata` records.
- **Isolated credential storage**: Opt-in web tokens are stored solely in Windows DPAPI or macOS Keychain with redirect-blocked HTTPS clients and strict host allowlists.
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
