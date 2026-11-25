# Figma on Linux via UMU / Proton

Run the Windows Figma Desktop client on Linux using `umu-launcher` and [`ucu-launcher-lib.sh`](../dotfiles/home/.ucu/ucu-launcher-lib.sh), and register a desktop URL handler so browser login (`figma://`) works seamlessly.

## Prerequisites

- **`umu-launcher`** installed (included in the `gaming` package group in [`ansible/inventory/group_vars/arch_desktop.yml`](../ansible/inventory/group_vars/arch_desktop.yml)).
- **Proton** installed (e.g. `GE-Proton` under `~/.local/share/Steam/compatibilitytools.d/`).
- **Dotfiles stowed** (`./stow.sh -s` or `make stow`) so `~/.ucu/ucu-launcher-lib.sh` is linked and `~/.ucu-launchers` is on `PATH` (configured in [`dotfiles/shell/fish/_env.fish`](../dotfiles/shell/fish/_env.fish)).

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

Create your launcher script (for example `~/.ucu-launchers/ucu-figma`, which is already on `PATH` in Fish) and source `$HOME/.ucu/ucu-launcher-lib.sh`.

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
chmod +x ~/.ucu-launchers/ucu-figma
```

### Why `GAME_ARGS` quoting matters

`ucu-launcher-lib.sh` builds `cmd="umu-run \"$GAME_EXE\" $GAME_ARGS"` and executes it through `bash -c`. Without `printf '%q'`, characters such as `?` and `&` in a `figma://` URL can be globbed or split by the shell.

## 3. Register the `figma://` URL handler

The browser can't open `figma://` links because Linux has no handler registered for that scheme. The Wine prefix may know about it, but your desktop doesn't. Registering a desktop entry launches `Figma.exe` with the URL as an argument in the same prefix, and Figma's single-instance logic forwards the link to the already-running window to complete login.

Create `~/.local/share/applications/figma-proton.desktop`, adjusting the `Exec=` path to wherever your script lives:

```ini
[Desktop Entry]
Name=Figma (Proton)
Exec=/home/hesam/.ucu-launchers/ucu-figma %u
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

## 5. Fix crash when opening a Figma file (`bindings.node` / `ISpellCheckerFactory`)

When opening a Figma file, Figma Desktop calls `GetAvailableDictionaries()` inside `resources/app.asar.unpacked/bindings.node`. That native module calls `CoCreateInstance` for Windows' `CLSID_SpellCheckerFactory` (`{7AB36653-1796-484B-BDFA-E74F1DB7C1DC}`). Because Wine/Proton does not implement Windows' `MsSpellCheckingFacility` COM server, `CoCreateInstance` fails, leaving an internal pointer `NULL` that `bindings.node` dereferences without checking — crashing `Figma.exe` with `0xc0000005` (seen in `AppData/Roaming/Figma/DesktopProfile/*/Crashpad/reports/*.dmp`).

Because `Figma.exe` ships with Electron ASAR integrity validation and auto-updates overwrite `app-*`, the cleanest persistent fix is to install a minimal COM stub DLL (`spellcheck_stub.dll`) in the Wine prefix that returns an empty language list.

1. Compile the stub DLL (requires `mingw-w64-gcc`, i.e. `x86_64-w64-mingw32-gcc`):

   ```bash
   cat <<'EOF' > /tmp/spellcheck_stub.c
   #define WIN32_LEAN_AND_MEAN
   #include <windows.h>
   #include <objbase.h>
   #include <objidl.h>

   static const CLSID CLSID_SpellCheckerFactory_Local = {
       0x7ab36653, 0x1796, 0x484b, {0xbd, 0xfa, 0xe7, 0x4f, 0x1d, 0xb7, 0xc1, 0xdc}
   };
   static const IID IID_ISpellCheckerFactory_Local = {
       0x8e018a9d, 0x2415, 0x4677, {0xbf, 0x08, 0x79, 0x4e, 0xa6, 0x1f, 0x94, 0xbb}
   };

   typedef struct { const IEnumStringVtbl *lpVtbl; } EmptyEnumString;
   static EmptyEnumString g_enum_string;

   static HRESULT STDMETHODCALLTYPE Enum_QueryInterface(IEnumString *This, REFIID riid, void **ppv) {
       if (!ppv) return E_POINTER;
       if (IsEqualIID(riid, &IID_IUnknown) || IsEqualIID(riid, &IID_IEnumString)) { *ppv = This; return S_OK; }
       *ppv = NULL; return E_NOINTERFACE;
   }
   static ULONG STDMETHODCALLTYPE Enum_AddRef(IEnumString *This) { (void)This; return 1; }
   static ULONG STDMETHODCALLTYPE Enum_Release(IEnumString *This) { (void)This; return 1; }
   static HRESULT STDMETHODCALLTYPE Enum_Next(IEnumString *This, ULONG celt, LPOLESTR *rgelt, ULONG *pceltFetched) {
       (void)This; (void)celt; (void)rgelt;
       if (pceltFetched) *pceltFetched = 0;
       return S_FALSE;
   }
   static HRESULT STDMETHODCALLTYPE Enum_Skip(IEnumString *This, ULONG celt) { (void)This; (void)celt; return S_FALSE; }
   static HRESULT STDMETHODCALLTYPE Enum_Reset(IEnumString *This) { (void)This; return S_OK; }
   static HRESULT STDMETHODCALLTYPE Enum_Clone(IEnumString *This, IEnumString **ppenum) {
       (void)This; if (!ppenum) return E_POINTER;
       *ppenum = (IEnumString *)&g_enum_string; return S_OK;
   }
   static const IEnumStringVtbl g_enum_vtbl = {
       Enum_QueryInterface, Enum_AddRef, Enum_Release, Enum_Next, Enum_Skip, Enum_Reset, Enum_Clone
   };
   static EmptyEnumString g_enum_string = { &g_enum_vtbl };

   typedef struct ISpellCheckerFactoryStub ISpellCheckerFactoryStub;
   typedef struct {
       HRESULT (STDMETHODCALLTYPE *QueryInterface)(ISpellCheckerFactoryStub *This, REFIID riid, void **ppv);
       ULONG   (STDMETHODCALLTYPE *AddRef)(ISpellCheckerFactoryStub *This);
       ULONG   (STDMETHODCALLTYPE *Release)(ISpellCheckerFactoryStub *This);
       HRESULT (STDMETHODCALLTYPE *get_SupportedLanguages)(ISpellCheckerFactoryStub *This, IEnumString **value);
       HRESULT (STDMETHODCALLTYPE *IsSupported)(ISpellCheckerFactoryStub *This, LPCWSTR languageTag, BOOL *value);
       HRESULT (STDMETHODCALLTYPE *CreateSpellChecker)(ISpellCheckerFactoryStub *This, LPCWSTR languageTag, void **value);
   } ISpellCheckerFactoryStubVtbl;
   struct ISpellCheckerFactoryStub { const ISpellCheckerFactoryStubVtbl *lpVtbl; };
   static ISpellCheckerFactoryStub g_factory;

   static HRESULT STDMETHODCALLTYPE Factory_QueryInterface(ISpellCheckerFactoryStub *This, REFIID riid, void **ppv) {
       if (!ppv) return E_POINTER;
       if (IsEqualIID(riid, &IID_IUnknown) || IsEqualIID(riid, &IID_ISpellCheckerFactory_Local)) { *ppv = This; return S_OK; }
       *ppv = NULL; return E_NOINTERFACE;
   }
   static ULONG STDMETHODCALLTYPE Factory_AddRef(ISpellCheckerFactoryStub *This) { (void)This; return 1; }
   static ULONG STDMETHODCALLTYPE Factory_Release(ISpellCheckerFactoryStub *This) { (void)This; return 1; }
   static HRESULT STDMETHODCALLTYPE Factory_GetSupportedLanguages(ISpellCheckerFactoryStub *This, IEnumString **value) {
       (void)This; if (!value) return E_POINTER;
       *value = (IEnumString *)&g_enum_string; return S_OK;
   }
   static HRESULT STDMETHODCALLTYPE Factory_IsSupported(ISpellCheckerFactoryStub *This, LPCWSTR languageTag, BOOL *value) {
       (void)This; (void)languageTag; if (!value) return E_POINTER;
       *value = FALSE; return S_OK;
   }
   static HRESULT STDMETHODCALLTYPE Factory_CreateSpellChecker(ISpellCheckerFactoryStub *This, LPCWSTR languageTag, void **value) {
       (void)This; (void)languageTag; if (value) *value = NULL;
       return E_INVALIDARG;
   }
   static const ISpellCheckerFactoryStubVtbl g_factory_vtbl = {
       Factory_QueryInterface, Factory_AddRef, Factory_Release,
       Factory_GetSupportedLanguages, Factory_IsSupported, Factory_CreateSpellChecker
   };
   static ISpellCheckerFactoryStub g_factory = { &g_factory_vtbl };

   typedef struct { const IClassFactoryVtbl *lpVtbl; } StubClassFactory;
   static StubClassFactory g_class_factory;

   static HRESULT STDMETHODCALLTYPE CF_QueryInterface(IClassFactory *This, REFIID riid, void **ppv) {
       if (!ppv) return E_POINTER;
       if (IsEqualIID(riid, &IID_IUnknown) || IsEqualIID(riid, &IID_IClassFactory)) { *ppv = This; return S_OK; }
       *ppv = NULL; return E_NOINTERFACE;
   }
   static ULONG STDMETHODCALLTYPE CF_AddRef(IClassFactory *This) { (void)This; return 1; }
   static ULONG STDMETHODCALLTYPE CF_Release(IClassFactory *This) { (void)This; return 1; }
   static HRESULT STDMETHODCALLTYPE CF_CreateInstance(IClassFactory *This, IUnknown *pUnkOuter, REFIID riid, void **ppv) {
       (void)This; if (!ppv) return E_POINTER;
       if (pUnkOuter) { *ppv = NULL; return CLASS_E_NOAGGREGATION; }
       return Factory_QueryInterface(&g_factory, riid, ppv);
   }
   static HRESULT STDMETHODCALLTYPE CF_LockServer(IClassFactory *This, BOOL fLock) { (void)This; (void)fLock; return S_OK; }
   static const IClassFactoryVtbl g_cf_vtbl = { CF_QueryInterface, CF_AddRef, CF_Release, CF_CreateInstance, CF_LockServer };
   static StubClassFactory g_class_factory = { &g_cf_vtbl };

   STDAPI DllGetClassObject(REFCLSID rclsid, REFIID riid, LPVOID *ppv) {
       if (!ppv) return E_POINTER;
       if (IsEqualCLSID(rclsid, &CLSID_SpellCheckerFactory_Local))
           return CF_QueryInterface((IClassFactory *)&g_class_factory, riid, ppv);
       *ppv = NULL; return CLASS_E_CLASSNOTAVAILABLE;
   }
   STDAPI DllCanUnloadNow(void) { return S_FALSE; }
   EOF

   cat <<'EOF' > /tmp/spellcheck_stub.def
   EXPORTS
       DllGetClassObject PRIVATE
       DllCanUnloadNow PRIVATE
   EOF

   x86_64-w64-mingw32-gcc -O2 -shared /tmp/spellcheck_stub.c /tmp/spellcheck_stub.def \
     -o "$HOME/Applications/figma/drive_c/windows/system32/spellcheck_stub.dll" -lole32 -luuid
   ```

2. Register the COM server in `HKLM` inside the prefix:

   ```bash
   WINEPREFIX="$HOME/Applications/figma" PROTONPATH="$HOME/.local/share/Steam/compatibilitytools.d/GE-Proton11-12" GAMEID="steam-default" \
     umu-run reg add 'HKLM\Software\Classes\CLSID\{7AB36653-1796-484B-BDFA-E74F1DB7C1DC}\InprocServer32' /ve /t REG_SZ /d 'C:\windows\system32\spellcheck_stub.dll' /f

   WINEPREFIX="$HOME/Applications/figma" PROTONPATH="$HOME/.local/share/Steam/compatibilitytools.d/GE-Proton11-12" GAMEID="steam-default" \
     umu-run reg add 'HKLM\Software\Classes\CLSID\{7AB36653-1796-484B-BDFA-E74F1DB7C1DC}\InprocServer32' /v ThreadingModel /t REG_SZ /d 'Both' /f
   ```

## 6. Graphics, Menus & Dark Mode

### Menus & Wayland (`--ozone-platform` does not apply)

`--ozone-platform=wayland` is a **Linux-only** Chromium/Electron flag and does not exist in the Windows `Figma.exe` binary. Under Proton, native popup menus (`Menu.buildFromTemplate`) render as classic Win32 popups, and window/overlay rendering depends on Wine's display driver and ANGLE backend:

- **Try Wine's native Wayland driver** inside `umu_env_hook()` (with `GAMESCOPE=0`, `ucu-launcher-lib.sh` leaves this enabled):
  ```bash
  export PROTON_ENABLE_WAYLAND=1
  ```
  *(Revert to `0` if popup menus misposition under `winewayland.drv`.)*
- **Adjust Wine DPI** (default is 96 DPI / `LogPixels=0x60`) if menus or text look too small:
  ```bash
  WINEPREFIX="$HOME/Applications/figma" PROTONPATH="$HOME/.local/share/Steam/compatibilitytools.d/GE-Proton11-12" GAMEID="steam-default" \
    umu-run winecfg
  ```
  *(Graphics → Screen resolution, e.g. 120 DPI for 125%.)*

### Switch to Vulkan rendering

`Figma.exe` ships with Chromium's ANGLE-Vulkan and Skia Vulkan backends (`use-gl`, `use-angle`, `DefaultANGLEVulkan`, `Vulkan`), and Proton prefixes register `winevulkan.json`. To enable Vulkan while preserving `figma://` URL forwarding, set `GAME_ARGS` in your launcher to:

```bash
GAME_ARGS="--use-gl=angle --use-angle=vulkan --enable-features=Vulkan,DefaultANGLEVulkan${1:+ $(printf '%q' "$1")}"
```

If ANGLE-Vulkan has rendering glitches on your GPU/Proton version, fall back to OpenGL (`--use-gl=angle --use-angle=gl`) or remove the flags to return to D3D11/DXVK.

### Enable Dark Mode

By default `AppData/Roaming/Figma/settings.json` sets `"themePreference": "system"`, and Wine does not set Windows' dark-mode personalization registry keys, so Figma stays in light mode.

1. **Set Figma's theme directly:**
   - In the app: **Figma menu → Preferences → Theme → Dark** (or Quick Actions `Ctrl+/` → `Theme` → `Dark`), **or**
   - With Figma closed, set `"themePreference": "dark"` in `$HOME/Applications/figma/drive_c/users/steamuser/AppData/Roaming/Figma/settings.json`.
2. **Tell Wine to report Windows dark mode** (so `"system"` also resolves to dark):
   ```bash
   WINEPREFIX="$HOME/Applications/figma" PROTONPATH="$HOME/.local/share/Steam/compatibilitytools.d/GE-Proton11-12" GAMEID="steam-default" \
     umu-run reg add 'HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' /v AppsUseLightTheme /t REG_DWORD /d 0 /f

   WINEPREFIX="$HOME/Applications/figma" PROTONPATH="$HOME/.local/share/Steam/compatibilitytools.d/GE-Proton11-12" GAMEID="steam-default" \
     umu-run reg add 'HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' /v SystemUsesLightTheme /t REG_DWORD /d 0 /f
   ```

## Troubleshooting & Useful Notes

- **Browser can't see the handler:** Chrome or Firefox may ask which app to use the first time — choose **Figma (Proton)** and tick **Always allow**. A Flatpak or Snap browser may not be able to call host handlers without extra permissions.
- **Nothing happens:** Temporarily change `Exec` in `figma-proton.desktop` to log output so you can inspect errors:
  ```ini
  Exec=sh -c '/home/hesam/.ucu-launchers/ucu-figma "$0" >/tmp/figma-url.log 2>&1' %u
  ```
- **Figma opens but doesn't log in:** The login code is one-time and short-lived, so retry the login from the browser to get a fresh link. Also confirm the running instance uses the same `WINE_PREFIX`, which it will if both launches use this same script.
- **Single-instance safety:** The second launch gets its own systemd scope (`game-umu-<timestamp>`), so its cleanup trap won't kill your already-running Figma window.
- **Debugging Proton logs:** Uncomment `export PROTON_LOG=1` inside `umu_env_hook()`. `ucu-launcher-lib.sh` sets `PROTON_LOG_DIR` to `$GAME_DIR` by default.
- **Application menu entry:** `NoDisplay=true` hides the URL handler from app menus (like KDE Kickoff/KRunner). If you also want Figma in your application launcher, set `NoDisplay=false` (or add a second `.desktop` entry without `%u`).
- **Keep `g_secret` private:** The `g_secret` query parameter in `figma://app_auth/redeem?...` URLs is a login token — treat it as spent and avoid pasting full auth links publicly.
