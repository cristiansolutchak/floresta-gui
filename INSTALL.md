# Installing Floresta

Floresta runs on macOS, Linux and Windows as a desktop app, and on an Umbrel home server as a web app. This guide covers downloading, checking and installing it on each, the first start, updates and removal.

The current version is a **release candidate** (v0.0.1-rc.1). See [CHANGELOG.md](CHANGELOG.md) for what is in it and the known issues.

## 1. Download

Open the [Releases](https://github.com/cristiansolutchak/floresta-gui/releases) page and pick the newest release. Download the file for your computer, plus `SHA256SUMS`:

| Your computer | File |
|---|---|
| Mac (Apple Silicon or Intel), macOS 11 or newer | `Floresta-<version>-macos-universal-unsigned.dmg` |
| Debian, Ubuntu, Linux Mint and other Debian-based Linux | `floresta-gui_<version>_amd64.deb` (most PCs) or `floresta-gui_<version>_arm64.deb` (ARM, such as a Raspberry Pi 4/5) |
| Other Linux (glibc 2.34 or newer) | `floresta-gui-<version>-linux-x64.tar.gz` or `floresta-gui-<version>-linux-arm64.tar.gz` |
| Windows 10 or 11, 64-bit | `floresta-gui-<version>-windows-x64.zip` |
| Umbrel | Nothing to download: see [Umbrel](#umbrel) |

The `.zip` for macOS is the same app as the `.dmg`; the app uses it for its own updates.

## 2. Check the download (recommended)

`SHA256SUMS` lists the checksum of every file in the release. Put it in the same folder as your download and run, in that folder:

- **macOS:** `shasum -a 256 -c SHA256SUMS --ignore-missing`
- **Linux:** `sha256sum -c SHA256SUMS --ignore-missing`
- **Windows** (PowerShell): `Get-FileHash .\floresta-gui-<version>-windows-x64.zip -Algorithm SHA256`, then compare the hash with the line for that file in `SHA256SUMS`.

Your file must say `OK` (or match). If it does not, delete it and download it again.

## 3. Install

### macOS

1. Open the `.dmg`. A window opens with Floresta and your Applications folder.
2. Drag **Floresta** onto **Applications**.
3. Eject the disk image (in Finder's sidebar) and open Floresta from Applications or Launchpad.

The app is not yet signed with an Apple Developer ID, so the first time macOS refuses to open it. Go to **System Settings → Privacy & Security**, scroll down to the message about Floresta and click **Open Anyway**. You only do this once.

### Linux (.deb)

```bash
sudo apt install ./floresta-gui_<version>_amd64.deb
```

Use the `arm64` file on ARM. The app is installed in `/opt/floresta-gui`; open **Floresta** from your applications menu, or run `floresta-gui` in a terminal. Installing it also removes the beta's `floresta-desktop` package if you had it.

### Linux (.tar.gz)

Unpack it into a folder you own, for example your home folder, and run the app:

```bash
tar -xzf floresta-gui-<version>-linux-x64.tar.gz
./floresta-gui/floresta_gui
```

Keep the folder somewhere you can write to: this copy updates itself.

### Windows

1. Right-click the `.zip`, choose **Extract All…**, and pick a folder you keep (for example `Documents\Floresta`).
2. Open that folder and run **floresta_gui.exe**.

The app is not code-signed yet, so Windows SmartScreen may say "Windows protected your PC". Click **More info**, then **Run anyway**. Everything the app needs is in the folder, including the Visual C++ runtime, so there is nothing else to install. To open it later, run `floresta_gui.exe` again, or right-click it and pin it to Start.

### Umbrel

1. In umbrelOS, open the **App Store**.
2. Open **Community App Stores** (in the App Store's menu), paste `https://github.com/cristiansolutchak/floresta-gui` and add it.
3. Open the **Floresta** store and install **Floresta**.
4. Open Floresta from your Umbrel's home screen. It uses your Umbrel login.

The app runs `florestad` inside Umbrel and keeps its data in the app's folder there. On your phone it adapts to the small screen. The Umbrel app has been checked against umbrelOS's code and run the way umbrelOS runs apps, but not yet on an Umbrel device: please report what you find.

For other home servers (Docker), see [Running on a home server](README.md#running-on-a-home-server-docker).

## 4. First start (desktop)

A short setup guides you through:

1. **Get Floresta.** The app downloads `florestad`, the Floresta node program, from its signed builds in [floresta-gui-release](https://github.com/cristiansolutchak/floresta-gui-release). Before installing, it checks the release's signature, the file's size and checksum, and the program's version. Nothing is downloaded until you click Install. Under **Advanced** you can instead use a `florestad` you built, or a node you already run.
2. **Network.** Mainnet (real bitcoin) by default; Signet, Testnet4 and Regtest are under Advanced.
3. **Data folder**, **sync method** (Swift Sync is the default on Mainnet and Signet) and **services** (the Electrum server for your wallets).

Then the node starts and the Overview shows the sync. When you close the window, the app stops the node cleanly. Next time, open the app and click **Start node** (a node the app left running, after a crash for example, is picked up again). On Umbrel the node starts by itself.

To connect a wallet such as Sparrow or Electrum, use the server address shown on the Wallet page (`127.0.0.1:50001:t` on Mainnet in Electrum).

## 5. Updates

- **macOS and the Linux `.tar.gz`:** the app checks for updates when it starts and every 12 hours, and installs them when you click **Update now** (or automatically, if you turn that on). Each update is checked against a signed manifest first.
- **Linux `.deb`:** the app downloads the new package and opens your system's installer.
- **Windows:** the app does not update itself yet. Download the new `.zip` from the Releases page and replace the folder.
- **Umbrel:** updates come through the Umbrel App Store.

The app also offers updates of `florestad` itself, on every platform. Settings, wallets and chain data are kept across updates.

**Coming from v0.0.1-beta?** The beta cannot update itself to this version, because the app was renamed. Install this version as above. On its first start it copies the beta's settings, installed `florestad` and wallet cache, and leaves the old folder in place.

## 6. Where your data lives

| | App data (settings, installed `florestad`, wallet cache) | Node data (chain state) |
|---|---|---|
| macOS | `~/Library/Application Support/io.github.cristiansolutchak.florestaGui` | `~/.floresta` (or the folder you chose) |
| Linux | `~/.local/share/floresta-gui` | `~/.floresta` (or the folder you chose) |
| Windows | `%LOCALAPPDATA%\floresta-gui` | `%USERPROFILE%\.floresta` (or the folder you chose) |
| Umbrel | The app's data folder on the Umbrel | Inside the same folder |

Each network gets its own subfolder in the node data folder.

## 7. Uninstall

Quit Floresta first, so the node stops.

- **macOS:** drag Floresta from Applications to the Trash.
- **Linux (.deb):** `sudo apt remove floresta-gui`.
- **Linux (.tar.gz) and Windows:** delete the app's folder.
- **Umbrel:** uninstall it from the Umbrel home screen.

Removing the app never deletes your data. To remove that too, delete the folders in [Where your data lives](#6-where-your-data-lives). The node data can be large; deleting it means syncing again from scratch next time.

## Help

- [README](README.md): what the app does and how to build it.
- [CHANGELOG.md](CHANGELOG.md): what changed and the known issues.
- [Issues](https://github.com/cristiansolutchak/floresta-gui/issues): report a problem. **Export Diagnostics** on the Logs page gathers what helps (it leaves out wallet descriptors and keys).
