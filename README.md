# flake-for-byond

Runs Dream Seeker, BYOND's Windows client, under Wine on Linux.

```sh
nix run github:sohfrog/flake-for-byond -- byond://HOST:PORT
```

Needs Nix with flakes enabled, on x86_64 Linux with an X11 or Xwayland display. The address is
optional.

The first run takes about three minutes. It downloads BYOND 516.1689 from byond.com, and the
Visual C++ runtime and the WebView2 runtime from Microsoft, and builds a 32-bit Wine prefix.
Everything is kept in `~/.local/share/flake-for-byond` (about 1.2 GB). Delete that directory to
start again.

## Graphics drivers

- **NixOS:** the system's drivers are used, NVIDIA's included.
- **Other distributions, Intel or AMD:** Mesa comes from Nix and uses the GPU.
- **Other distributions, NVIDIA:** NVIDIA's libraries must match the machine's kernel module, so
  Nix cannot supply them. Run through [nixGL](https://github.com/nix-community/nixGL):

  ```sh
  nix run --impure github:nix-community/nixGL -- nix run github:sohfrog/flake-for-byond -- byond://HOST:PORT
  ```

  Without it Dream Seeker still runs, drawing in software.

## What the prefix holds

Wine 11.21 (Staging) and only what Dream Seeker was found to need on it:

1. Microsoft's Visual C++ runtime. BYOND needs `mfc140u.dll`, which Wine lacks.
2. `d3dx9_43.dll` and `d3dcompiler_43.dll` from BYOND's own download, in place of Wine's. With
   Wine's the map is drawn dark and in the wrong colours.
3. The WebView2 runtime (Evergreen, 32-bit), with the one browser flag
   `--disable-direct-composition`. Without the flag WebView2's GPU process crashes repeatedly.

Wine 11.0 does not work: Dream Seeker closes every WebView2 panel two seconds after connecting.

## Settings

| Variable | Meaning |
| --- | --- |
| `BYOND_VERSION`, `BYOND_SHA256` | Another BYOND build and the sha256 of its `VERSION_byond.zip` |
| `DREAMSEEKER_DESKTOP=WxH` | Run inside a Wine desktop window of that size |
| `WINEDEBUG` | Wine's messages (off by default) |

## What was tested

On NixOS with an NVIDIA GPU, against tgstation, inside a Wine desktop window: the map renders on
the GPU, and the map, status panel and chat follow the window when it is maximised, restored and
resized by dragging.

Not tested: running without a Wine desktop window, the Mesa and nixGL paths, and tgui windows.

Known: the status panel can stay blank after connecting until the window is resized once.

## Without Nix

`dreamseeker.sh` also runs as a file, with the machine's own Wine and graphics drivers. It needs
`curl`, `unzip` and `cabextract`. With `osslsigncode` installed it also checks Microsoft's
signature on the two installers it downloads. On Debian:

```sh
sudo dpkg --add-architecture i386 && sudo apt update
sudo apt install curl unzip cabextract osslsigncode
bash dreamseeker.sh byond://HOST:PORT
```

Wine must be 11.14 or newer (11.21 Staging is the one tested), which means WineHQ's packages
rather than Debian's. WineHQ's Wine is built only for the new WoW64 mode and refuses a 32-bit
prefix ("WINEARCH is set to 'win32' but this is not supported in wow64 mode"). There, run
`WINEARCH=win64 bash dreamseeker.sh byond://HOST:PORT`, which makes a 64-bit prefix with the 64-bit
WebView2 runtime (the 32-bit one dies in that mode). This has not been tested. The Nix command above brings a true 32-bit Wine.
