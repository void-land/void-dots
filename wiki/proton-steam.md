# Windows Steam on Linux via UMU / Proton

Run the Windows Steam client (`Steam.exe`) on Linux using `umu-launcher`, `GE-Proton` (or `Proton-CachyOS`), and [`ucu-launcher-lib.sh`](../dotfiles/home/.ucu/ucu-launcher-lib.sh), working around Proton's built-in `steam.exe` bridge.

## Prerequisites

- **`umu-launcher`** installed (included in the `gaming` package group in [`ansible/inventory/group_vars/arch_desktop.yml`](../ansible/inventory/group_vars/arch_desktop.yml)).
- **Proton** installed (e.g. `GE-Proton` under `~/.local/share/Steam/compatibilitytools.d/`, or `Proton-CachyOS`).
- **Dotfiles stowed** (`./stow.sh -s` or `make stow`) so `~/.ucu/ucu-launcher-lib.sh` is linked and `~/.ucu-launchers` is on `PATH` (configured in [`dotfiles/shell/fish/_env.fish`](../dotfiles/shell/fish/_env.fish)).

## Why Proton blocks Windows `Steam.exe` by default

Both `GE-Proton` and `Proton-CachyOS` inherit Valve's `proton` wrapper script, which hardcodes a Wine DLL/EXE override forcing every `steam.exe` launch to load Proton's built-in fake `steam.exe` shim instead of the real binary:

```python
self.dlloverrides = {
    "steam.exe": "b", #always use our special built-in steam.exe
    ...
}
```

When you launch Windows `Steam.exe` normally through `umu-run`, `steam-0.log` (`PROTON_LOG=1`) shows:

```text
trace:loaddll:build_module Loaded L"C:\Program Files (x86)\SteamWindows\Steam.exe" at 7BFC0000: builtin
steam-runtime-steam-remote: Steam is not running: No such device or address
err:steam:steam_command_handler Forwarding "C:\Program Files (x86)\SteamWindows\Steam.exe" to native steam failed, status 0xc0000005.
```

Two important details explain why the obvious workaround fails and why `GAMEID="umu-352130"` works:

- **`WINEDLLOVERRIDES="steam.exe=n"` does not work:** Proton appends `self.dlloverrides` *after* your `WINEDLLOVERRIDES` (`steam.exe=n;steam.exe=b`), and Wine resolves duplicate overrides **last-wins**, so Proton's `steam.exe=b` still wins.
- **Built-in exemption (`352130`):** Proton's `proton` script explicitly deletes `self.dlloverrides["steam.exe"]` when `SteamGameId == "352130"` (Locoland, whose game executable happens to be named `steam.exe`). `GE-Proton` has no protonfixes or other special cases tied to `352130`.
- **`GAMEID` must start with `umu-`:** `umu-run` ignores `STEAM_APP_ID` / `STEAM_COMPAT_APP_ID` and only populates `SteamGameId` from `GAMEID` when it matches `umu-<id>`. Setting `GAMEID="umu-352130"` makes `umu-run` pass `SteamGameId=352130` to Proton.

## 1. Download and install Windows Steam

Download the official Windows Steam installer (`SteamSetup.exe`) from <https://store.steampowered.com/about/> (direct link: <https://cdn.fastly.steamstatic.com/client/installer/SteamSetup.exe>).

Run the installer into your dedicated UMU/Wine prefix (`$HOME/Games/.umu-prefixes/steam`) directly with `umu-run` (or with a temporary installer script based on [`ucu-example`](../dotfiles/home/.ucu/ucu-example)):

```bash
WINEPREFIX="$HOME/Games/.umu-prefixes/steam" \
PROTONPATH="$HOME/.local/share/Steam/compatibilitytools.d/GE-Proton11-16" \
GAMEID="umu-352130" \
umu-run "$HOME/Downloads/SteamSetup.exe"
```

> **Important:** During installation, choose a separate destination folder such as `C:\Program Files (x86)\SteamWindows` instead of the default `C:\Program Files (x86)\Steam`. Proton copies its own compatibility shim files (`steamclient.dll`, `steamclient64.dll`, `Steam.dll`, `steam.exe`, etc.) into `drive_c/Program Files (x86)/Steam` whenever it initializes or updates a prefix.

Once the installer finishes, confirm that `Steam.exe` exists at the expected path:

```bash
ls -l "$HOME/Games/.umu-prefixes/steam/drive_c/Program Files (x86)/SteamWindows/Steam.exe"
```

> **Note:** `ucu-launcher-lib.sh` validates that `GAME_EXE` exists before launching and will exit with an error if Steam is not installed at that path yet.

## 2. Create the Steam launcher script

Create `~/.ucu-launchers/ucu-steam` (which is already on `PATH` in Fish) and source `$HOME/.ucu/ucu-launcher-lib.sh`:

```bash
#!/bin/bash
source "$HOME/.ucu/ucu-launcher-lib.sh"

# ==============================================================================
# APPLICATION CONFIGURATION
# ==============================================================================
GAME_NAME="Steam"
GAME_DIR="$HOME/Games/.umu-prefixes/steam/drive_c/Program Files (x86)/SteamWindows"
GAME_EXE="$GAME_DIR/Steam.exe"
WINE_PREFIX="$HOME/Games/.umu-prefixes/steam"

# umu-run derives SteamGameId from GAMEID when prefixed with "umu-".
# SteamGameId=352130 triggers Proton's built-in exemption that removes
# its hardcoded "steam.exe=b" override so the real Steam.exe runs.
GAMEID="umu-352130"
STEAM_APP_ID="0"
PROTONPATH="$HOME/.local/share/Steam/compatibilitytools.d/GE-Proton11-16"

# Add "-no-cef-sandbox" if the Steam web UI renders blank or steamwebhelper crashes
GAME_ARGS=""

umu_env_hook() {
	export PROTON_GAMEMODE=0
	export PROTON_USE_NTSYNC=0
	export PROTON_FORCE_LARGE_ADDRESS_AWARE=1

	# XWayland generally behaves better for desktop CEF/Chromium windows
	export PROTON_ENABLE_WAYLAND=0

	# Keep protonfixes off so nothing ever attaches to App ID 352130
	export PROTONFIXES_DISABLE=1

	export PROTON_FSR4_UPGRADE=0
	export PROTON_FSR4_INDICATOR=0

	GAMESCOPE=0
	export MANGOHUD=0
	# export PROTON_LOG=1
}

umu_launch_game
```

Adjust `PROTONPATH` to match your installed `GE-Proton` or `Proton-CachyOS` directory, then make the script executable:

```bash
chmod +x ~/.ucu-launchers/ucu-steam
```

Launch with:

```bash
ucu-steam
```

## 3. Alternative approaches

If you prefer not to rely on Proton's `umu-352130` exemption:

- **Use standard Wine (cleanest option):** Run `Steam.exe` with system Wine (`/usr/bin/wine`) or a standalone Wine-Staging / Kron4ek build. Plain Wine does not ship Proton's fake `steam.exe` shim, `steam.exe=b` override, or `C:\Program Files (x86)\Steam` prefix shims:
  ```bash
  WINEPREFIX="$HOME/Games/.wine-prefixes/steam" \
    wine "$HOME/Games/.wine-prefixes/steam/drive_c/Program Files (x86)/Steam/Steam.exe"
  ```
- **Invoke Proton's Wine binary directly:** Call `$PROTONPATH/files/bin/wine` directly with `WINEPREFIX` instead of going through `umu-run`, bypassing the `proton` Python wrapper that injects `steam.exe=b`.
- **Patch a copied Proton directory:** Copy the Proton tool folder and remove `"steam.exe": "b"` from `self.dlloverrides` in its `proton` script.

## Troubleshooting & Useful Notes

- **Steam still doesn't launch and log shows `Steam.exe ...: builtin`:** Verify `GAMEID` is `"umu-352130"` (with the `umu-` prefix). Setting only `STEAM_APP_ID="352130"` has no effect because `umu-run` overwrites `SteamGameId` from `GAMEID`.
- **Blank/black window or `steamwebhelper.exe` crashes:** Set `GAME_ARGS="-no-cef-sandbox"` in `~/.ucu-launchers/ucu-steam` to disable Chromium's sandbox inside Wine/Proton.
- **Keep Steam out of `C:\Program Files (x86)\Steam`:** Installing into `SteamWindows` (or another custom folder) avoids collisions with the shim DLLs Proton copies into `drive_c/Program Files (x86)/Steam`.
- **Using `Proton-CachyOS`:** `Proton-CachyOS` uses the same `proton` wrapper logic as `GE-Proton`, so the same `GAMEID="umu-352130"` configuration applies — just point `PROTONPATH` to your `proton-cachyos` / `proton-cachyos-slr` directory.
- **Debugging Proton logs:** Uncomment `export PROTON_LOG=1` inside `umu_env_hook()`. `ucu-launcher-lib.sh` writes logs to `$GAME_DIR` by default (e.g. `steam-352130.log`). Confirm the log line for `Steam.exe` says `: native` rather than `: builtin`.
