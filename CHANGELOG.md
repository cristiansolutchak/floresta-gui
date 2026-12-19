# Changelog

## v0.0.1-rc.2 (2026-12-19), release candidate

Second release candidate for 0.0.1. It fixes the two problems rc.1 showed on a Windows PC, and the sync screens now say that closing the window stops the node. It still installs Floresta v0.10.0, and the Docker and Umbrel image stays `0.0.1-rc.1`, because nothing in it changed.

### Changes

- **Windows and Linux:** opening the app while it is already open (a pinned taskbar icon, a shortcut, or the program again) now brings the open window forward. It used to open a second window, and both windows controlled the same node. A minimized window is restored. macOS already worked this way.
- **Installing Floresta:** when a file step failed, the install stayed on its last step for good, on Windows even after reopening the app. Now it stops with the reason and offers Try again. On Windows it waits up to 20 seconds for a file that an antivirus or a running program has open. It also keeps a copy of the same build already in place (for example one still running after a reset) instead of replacing it. An old version that is still in use no longer makes the install fail.
- **Cancel** now works in every install step, and shows "Cancelling…" as soon as you press it. A cancelled check offers Try again instead of Resume download.
- **Syncing:** the banner above the sync progress no longer says you can leave the node running in the background. On macOS, Windows and Linux closing the window quits the app and stops the node, so the banner now says to keep the window open: sync resumes where it stopped the next time the node starts, but Swift Sync starts again from block 0. Syncing with the window closed is planned for a later release.
- **Tried on a Windows PC:** rc.1 had only run on a Windows Server CI runner. These fixes were checked on a Windows PC: Floresta installs `florestad` there, and opening the app again brings its window forward.

### Downloads

| File | For |
|---|---|
| `Floresta-0.0.1-rc.2-macos-universal-unsigned.dmg` | macOS 11+, Apple Silicon and Intel |
| `Floresta-0.0.1-rc.2-macos-universal-unsigned.zip` | The same app, as used by in-app updates |
| `floresta-gui_0.0.1-rc.2_arm64.deb`, `floresta-gui_0.0.1-rc.2_amd64.deb` | Debian, Ubuntu and derivatives |
| `floresta-gui-0.0.1-rc.2-linux-arm64.tar.gz`, `floresta-gui-0.0.1-rc.2-linux-x64.tar.gz` | Other Linux; unpack into a folder you own (it then updates itself) |
| `floresta-gui-0.0.1-rc.2-windows-x64.zip` | Windows 10+ x64; unpack and run `floresta_gui.exe` |
| `SHA256SUMS` | Checksums of every file above |

Coming from rc.1: install this version over it as [INSTALL.md](INSTALL.md) shows (on Windows, replace the folder). Settings, wallets and chain data are kept. The Docker image is still `ghcr.io/cristiansolutchak/floresta-gui:0.0.1-rc.1`.

### Platforms

| Platform | Status |
|---|---|
| macOS 11+ (universal app) | Run on Apple Silicon during development; Intel builds only under Rosetta. |
| Linux arm64 and x64 (glibc 2.34+) | Built and packaged in clean Debian 12 containers, where opening the app a second time keeps one window. Other distributions and desktops are untested. |
| Windows 10+ x64 | Built, packaged and opened on a Windows Server 2022 CI runner, where the integration tests install and run `florestad` v0.10.0. Tried on a Windows PC with these fixes. No in-app updates. |
| Docker (linux/amd64, linux/arm64) | Unchanged from rc.1. Installed from the community app store in umbrelOS 2.0.1 running in Docker; not yet tried on an Umbrel device. |

### Known issues

- Closing the window or quitting stops the node, so a sync goes on only while the app is open. Syncing with the window closed is planned for a later release.
- The macOS app is not signed with an Apple Developer ID or notarized, so its first launch needs System Settings → Privacy & Security → **Open Anyway**. The Windows app is not code-signed either.
- Floresta does not report the progress of backfill or of a wallet rescan.
- Swift Sync starts again from the first block if the node stops before it finishes, and its progress is known only for a node this app started.
- Add Peer takes IP addresses only, although `florestad` v0.10.0 also accepts host names.
- After downloading headers, Floresta can stall while it checks that its peers agree. The app notices, disconnects peers on another chain and, if needed, restarts the node.
- v0.0.1-beta cannot update itself to this version: install it from the Releases page.
- The `florestad` manifest expires on 2027-06-16 and must be re-signed before then.

## v0.0.1-rc.1 (2026-12-19), release candidate

Release candidate for 0.0.1. It installs Floresta v0.10.0, adds a Windows package and a home-server image for Docker and Umbrel, and helps a node that fell far behind catch up.

### Floresta v0.10.0

- The app installs `florestad` **v0.10.0** (tag `cff054c`), built from the signed tag and published, with its build records, in [floresta-gui-release](https://github.com/cristiansolutchak/floresta-gui-release). Swift Sync is now part of a tagged release.
- v0.10.0's RPC requires a login with the cookie file the node writes (`<data folder>/.cookie`). The app sends it on every call and never shows or stores it. A node on the RPC port that refuses it (another account's node, or Bitcoin Core) is reported as "Port in use" and not used.
- These builds are listed in a new signed manifest that only this version reads, so the beta is never offered a `florestad` it cannot log in to. A manifest can now name the oldest app a `florestad` works with, and the app refuses one that needs a newer app.
- The Logs filters understand v0.10.0's short log targets, and Peers shows its connection kinds as Full relay, Block relay, Manual, Feeler or Address fetch.
- Screens that described Floresta 0.9.1 were re-checked against v0.10.0.

### Sync

- When the node is more than 288 blocks behind, the app looks for Utreexo archive peers (the ones that keep every block): peers that keep only recent blocks cannot help it catch up. If it stalls with fewer than two, the notice says so and points to Add Peer.
- Add Peer warns before adding a peer that keeps only recent blocks while the node is far behind.
- Stop and Restart say that Swift Sync's progress will be lost (Floresta keeps it in memory only), and the whole window says "Stopping" as soon as a stop starts.

### Wallet

- Import zpub and ypub keys, as Electrum shows them: the app turns them into descriptors.
- A rescan waits until the node has block filters up to the tip, so it no longer misses history right after a sync. The Wallet page shows the filter download.
- The Electrum server string wallets accept (`127.0.0.1:50001:t`) is shown in large type, with Copy for Electrum.

### Home server and Umbrel

- The app also runs in a browser: a small server runs `florestad` and serves the web build. One Docker image holds both, for linux/amd64 and linux/arm64: `ghcr.io/cristiansolutchak/floresta-gui:0.0.1-rc.1`. On a phone the page uses a bottom bar instead of the sidebar.
- Umbrel: add `https://github.com/cristiansolutchak/floresta-gui` as a community app store in umbrelOS and install Floresta, which runs that image behind Umbrel's own login. Checked against umbrelOS's code and run the way umbrelOS runs apps, but not yet tried on an Umbrel device.

### Other changes

- Resetting the node's data shows its progress and removes every file `florestad` creates, except the Swift Sync hints file.
- macOS: double-clicking the top bar zooms the window, as a title bar does.
- macOS: the `.dmg` window shows how to install (drag Floresta into Applications), and the licence files moved inside the app.
- Windows: the `.zip` includes the Visual C++ runtime the app needs, so it starts on a PC without the Visual C++ Redistributable, and its checksum file has Unix line endings.
- Clearer status, sync and setup wording.

### Renamed to floresta-gui

The project is now **floresta-gui**, and the app is called **Floresta**. The repository, packages, app identifiers and data folders changed with the name:

| | v0.0.1-beta | Now |
|---|---|---|
| macOS bundle id | `io.github.cristiansolutchak.florestaDesktop` | `io.github.cristiansolutchak.florestaGui` |
| Linux package | `floresta-desktop` | `floresta-gui` (replaces `floresta-desktop`) |
| Linux and Windows downloads | `floresta-desktop-…` | `floresta-gui-…` |
| App data folder | `…florestaDesktop`, `~/.local/share/floresta-desktop`, `%LOCALAPPDATA%\floresta-desktop` | `…florestaGui`, `~/.local/share/floresta-gui`, `%LOCALAPPDATA%\floresta-gui` |

- On its first start, the new version copies the beta's settings, installed `florestad` and wallet cache from the old folder. The old folder is left in place and can be deleted afterwards. Chain data (`~/.floresta` or your folder) was never in it and is not touched.
- The beta cannot update itself to this version, because the package name changed. Install it from the Releases page instead. On Linux, `apt install` removes the old `floresta-desktop` package.
- Developers: the Dart package is `floresta_gui`, the binary `floresta_gui`, and the test override `FLORESTA_GUI_DATA_ROOT`.

### Downloads

| File | For |
|---|---|
| `Floresta-0.0.1-rc.1-macos-universal-unsigned.dmg` | macOS 11+, Apple Silicon and Intel |
| `Floresta-0.0.1-rc.1-macos-universal-unsigned.zip` | The same app, as used by in-app updates |
| `floresta-gui_0.0.1-rc.1_arm64.deb`, `floresta-gui_0.0.1-rc.1_amd64.deb` | Debian, Ubuntu and derivatives |
| `floresta-gui-0.0.1-rc.1-linux-arm64.tar.gz`, `floresta-gui-0.0.1-rc.1-linux-x64.tar.gz` | Other Linux; unpack into a folder you own (it then updates itself) |
| `floresta-gui-0.0.1-rc.1-windows-x64.zip` | Windows 10+ x64; unpack and run `floresta_gui.exe` |
| `SHA256SUMS` | Checksums of every file above |

The Docker image is `ghcr.io/cristiansolutchak/floresta-gui:0.0.1-rc.1`.

### Platforms

| Platform | Status |
|---|---|
| macOS 11+ (universal app) | Run on Apple Silicon during development; Intel builds only under Rosetta. |
| Linux arm64 and x64 (glibc 2.34+) | Built and packaged in clean Debian 12 containers. Other distributions are untested. |
| Windows 10+ x64 | Built, packaged and opened on a Windows Server 2022 CI runner, where the integration tests install and run `florestad` v0.10.0. Not yet tried on a Windows 10 or 11 PC. No in-app updates. |
| Docker (linux/amd64, linux/arm64) | Image run with Docker on both, and the way umbrelOS runs apps; not yet tried on an Umbrel device. |

### Known issues

- The macOS app is not signed with an Apple Developer ID or notarized, so its first launch needs System Settings → Privacy & Security → **Open Anyway**. The Windows app is not code-signed either.
- Floresta does not report the progress of backfill or of a wallet rescan.
- Swift Sync starts again from the first block if the node stops before it finishes, and its progress is known only for a node this app started.
- Add Peer takes IP addresses only, although `florestad` v0.10.0 also accepts host names.
- After downloading headers, Floresta can stall while it checks that its peers agree. The app notices, disconnects peers on another chain and, if needed, restarts the node.
- The beta cannot update itself to this version: install it from the Releases page.
- The `florestad` manifest expires on 2027-06-16 and must be re-signed before then.

## v0.0.1-beta (2026-11-13), first public pre-release

Floresta Desktop installs, configures, runs and monitors a [Floresta](https://github.com/getfloresta/Floresta) Bitcoin node (`florestad`) without the terminal, and follows watch-only wallets.

### What it does

- **Installs florestad** from signed builds published in [floresta-gui-release](https://github.com/cristiansolutchak/floresta-gui-release).
  - The build is Floresta `master` at `3a47993`. It reports `v0.9.0` but is newer than the `v0.9.1` tag and includes Swift Sync; the app shows it as "v0.9.0 (master 3a47993)".
  - Before installing, the app checks:
    - the manifest's Ed25519 signature, expiry and serial;
    - each download's size and SHA-256;
    - the binary's `--version`.
  - From Advanced setup you can instead:
    - point the app at a `florestad` you built (one in a Nix profile is found automatically);
    - connect it to a node you already run (Docker, a Nix service, a terminal). The app first checks that Floresta answers on the expected network, and warns when a Docker container exposes the RPC beyond this computer.
- **Setup wizard:** network (mainnet by default; test networks under Advanced), data folder, sync method and services.
- **Sync methods:**
  - **Swift Sync** (default for new mainnet and signet nodes): the app downloads the network's hints file, then the node processes blocks from the first one in parallel, without Utreexo proofs. Progress is read from the node's output.
  - **Fast Start** (assume-utreexo, with background backfill).
  - **Full validation.**
- **Runs the node as a child process:**
  - RPC bound to `127.0.0.1` only, and the data folder private to your user;
  - a clean stop when you quit;
  - it reconnects to a node left running by an earlier session.
- **Dashboard:**
  - Overview and Sync, where blocks this node verified are kept apart from what it accepted;
  - Peers, with Add Peer;
  - RPC and Electrum consoles: read-only templates, state-changing calls ask first, and key material is refused;
  - Logs, with filters and Export Diagnostics;
  - Settings, and Help with the licences.
- **Watch-only wallet:** balances, addresses and activity from public descriptors, checked against the node. It never asks for, stores or sends private keys or seed phrases, and it cannot sign or send.
- **Updates** for the app and for `florestad`:
  - a check at start and every 12 hours, with Update now or Later;
  - an optional automatic mode;
  - each package is verified against a signed manifest before it is installed;
  - settings, wallets and chain data are kept.

  The macOS app and the Linux `.tar.gz` update themselves; the `.deb` goes through the system installer.
- **Recovers from:**
  - a node that crashes;
  - a node that stalls in header selection;
  - a damaged florestad wallet store, which is moved aside after you confirm, never deleted.

### Downloads

| File | For |
|---|---|
| `Floresta-0.0.1-beta-macos-universal-unsigned.dmg` | macOS 11+, Apple Silicon and Intel |
| `Floresta-0.0.1-beta-macos-universal-unsigned.zip` | The same app, as used by in-app updates |
| `floresta-desktop_0.0.1-beta_arm64.deb`, `floresta-desktop_0.0.1-beta_amd64.deb` | Debian, Ubuntu and derivatives |
| `floresta-desktop-0.0.1-beta-linux-arm64.tar.gz`, `floresta-desktop-0.0.1-beta-linux-x64.tar.gz` | Other Linux; unpack into a folder you own (it then updates itself) |
| `SHA256SUMS` | Checksums of every file above |

### Platforms

| Platform | Status |
|---|---|
| macOS 11+ (universal app) | Tested on Apple Silicon. Intel builds tested under Rosetta only. |
| Linux arm64 and x64 (Debian 12 or newer) | Built and packaged in clean Debian 12 containers. |
| Windows 10+ x64 | Builds in CI; **not tested on Windows and not packaged in this release**. |

### Known issues

- **The macOS app is not signed with an Apple Developer ID.** Gatekeeper blocks the first launch: open System Settings → Privacy & Security and choose **Open Anyway**.
- **Mainnet sync can still slow down at the end.** After Swift Sync, the most recent blocks need peers that serve Utreexo proofs, and few are online. The app looks for them, adds the ones it can verify, and shows "Stalled" with an explanation when progress stops.
- **Swift Sync progress is only known for a node this app started**, because no RPC reports it. With "Write a log file" on, Swift Sync writes one line per block to `debug.log`.
- **The node's background re-check of the snapshot (backfill)** reports no progress, so the app describes it in words instead of a percentage.
- **The florestad release manifest expires on 2027-05-12** and must be re-signed before then.
