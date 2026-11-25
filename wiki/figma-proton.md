# Figma on Linux via UMU / Proton

Run the Windows Figma Desktop client on Linux using `umu-launcher` and [`ucu-launcher-lib.sh`](../dotfiles/home/.ucu/ucu-launcher-lib.sh), and register a desktop URL handler so browser login (`figma://`) works seamlessly.

## Prerequisites

- **`umu-launcher`** installed (included in the `gaming` package group in [`ansible/inventory/group_vars/arch_desktop.yml`](../ansible/inventory/group_vars/arch_desktop.yml)).
- **Proton** installed (e.g. `GE-Proton` under `~/.local/share/Steam/compatibilitytools.d/`).
- **Dotfiles stowed** (`./stow.sh -s` or `make stow`) so `~/.ucu/ucu-launcher-lib.sh` is linked and `~/.umu-launchers` is on `PATH` (configured in [`dotfiles/shell/fish/_env.fish`](../dotfiles/shell/fish/_env.fish)).

## 1. Download and install Figma

Download the official Windows installer:

- **Figma download link:** <https://www.figma.com/download/desktop/win> (downloads `FigmaSetup.exe`)

Run the installer into your dedicated UMU/Wine prefix (`$HOME/Applications/figma`) before setting up the main launcher. You can do this either directly with `umu-run` or with a temporary installer script based on [`ucu-example`](../dotfiles/home/.ucu/ucu-example):

```bash
WINEPREFIX="$HOME/Applications/figma" \
PROTONPATH="$HOME/.local/share/Steam/compatibilitytools.d/GE-Proton11-12" \
GAMEID="steam-default" \
umu-run "$HOME/Downloads/FigmaSetup.exe"
```

Once the installer finishes, confirm that `Figma.exe` is installed at the expected path inside the prefix (`steamuser` is the default Windows username used by Proton/UMU):

```bash
ls -l "$HOME/Applications/figma/drive_c/users/steamuser/AppData/Local/Figma/Figma.exe"
```

> **Note:** `ucu-launcher-lib.sh` validates that `GAME_EXE` exists before launching and will exit with an error if Figma is not installed at that path yet.

## 2. Create the Figma launcher script

Create your launcher script (for example `~/.umu-launchers/ucu-figma`, which is already on `PATH` in Fish) and source `$HOME/.ucu/ucu-launcher-lib.sh`.

Make sure the installed paths match your setup and update `GAME_ARGS` so it accepts the first argument, safely quoted:

```bash
#!/bin/bash
source "$HOME/.ucu/ucu-launcher-lib.sh"

# ==============================================================================
# APPLICATION CONFIGURATION
# ==============================================================================
GAME_NAME="Figma"
GAME_DIR="/home/hesam/Applications/figma/drive_c/users/steamuser/AppData/Local/Figma"
GAME_EXE="$GAME_DIR/Figma.exe"
WINE_PREFIX="$HOME/Applications/figma"

STEAM_APP_ID="0"
GAMEID="steam-default"
PROTONPATH="$HOME/.local/share/Steam/compatibilitytools.d/GE-Proton11-12"
GAME_ARGS="${1:+$(printf '%q' "$1")}"

umu_env_hook() {
	export PROTON_GAMEMODE=1
	export PROTON_USE_NTSYNC=1
	export PROTON_FORCE_LARGE_ADDRESS_AWARE=1

	# XWayland generally works better for desktop Electron apps + URL forwarding
	export PROTON_ENABLE_WAYLAND=0
	export UMU_CONTAINER_NSENTER=1

	GAMESCOPE=0
	export MANGOHUD=0
	# export PROTON_LOG=1
}

umu_launch_game
```

Adjust `/home/hesam` in `GAME_DIR` (or use `"$HOME/Applications/..."`) and `PROTONPATH` to match your machine, then make the script executable:

```bash
chmod +x ~/.umu-launchers/ucu-figma
```

### Why `GAME_ARGS` quoting matters

`ucu-launcher-lib.sh` builds `cmd="umu-run \"$GAME_EXE\" $GAME_ARGS"` and executes it through `bash -c`. Without `printf '%q'`, characters such as `?` and `&` in a `figma://` URL can be globbed or split by the shell.

## 3. Register the `figma://` URL handler

The browser can't open `figma://` links because Linux has no handler registered for that scheme. The Wine prefix may know about it, but your desktop doesn't. Registering a desktop entry launches `Figma.exe` with the URL as an argument in the same prefix, and Figma's single-instance logic forwards the link to the already-running window to complete login.

Create `~/.local/share/applications/figma-proton.desktop`, adjusting the `Exec=` path to wherever your script lives:

```ini
[Desktop Entry]
Name=Figma (Proton)
Exec=/home/hesam/.umu-launchers/ucu-figma %u
Type=Application
NoDisplay=true
Terminal=false
MimeType=x-scheme-handler/figma;
```

Register the MIME handler and verify it:

```bash
update-desktop-database ~/.local/share/applications
xdg-mime default figma-proton.desktop x-scheme-handler/figma
xdg-mime query default x-scheme-handler/figma   # should print figma-proton.desktop
```

## 4. Test

Start Figma through your launcher first (`ucu-figma`) so the link goes to the running instance, then log in from the browser.

You can also test the scheme handler without a browser:

```bash
xdg-open 'figma://app_auth/redeem?g_secret=TEST'
```

That should launch your script with the URL (a fake secret will fail auth, which still proves the handler works).

## Troubleshooting & Useful Notes

- **Browser can't see the handler:** Chrome or Firefox may ask which app to use the first time — choose **Figma (Proton)** and tick **Always allow**. A Flatpak or Snap browser may not be able to call host handlers without extra permissions.
- **Nothing happens:** Temporarily change `Exec` in `figma-proton.desktop` to log output so you can inspect errors:
  ```ini
  Exec=sh -c '/home/hesam/.umu-launchers/ucu-figma "$0" >/tmp/figma-url.log 2>&1' %u
  ```
- **Figma opens but doesn't log in:** The login code is one-time and short-lived, so retry the login from the browser to get a fresh link. Also confirm the running instance uses the same `WINE_PREFIX`, which it will if both launches use this same script.
- **Single-instance safety:** The second launch gets its own systemd scope (`game-umu-<timestamp>`), so its cleanup trap won't kill your already-running Figma window.
- **Debugging Proton logs:** Uncomment `export PROTON_LOG=1` inside `umu_env_hook()`. `ucu-launcher-lib.sh` sets `PROTON_LOG_DIR` to `$GAME_DIR` by default.
- **Application menu entry:** `NoDisplay=true` hides the URL handler from app menus (like KDE Kickoff/KRunner). If you also want Figma in your application launcher, set `NoDisplay=false` (or add a second `.desktop` entry without `%u`).
- **Keep `g_secret` private:** The `g_secret` query parameter in `figma://app_auth/redeem?...` URLs is a login token — treat it as spent and avoid pasting full auth links publicly.
