#!/usr/bin/env bash
# Dream Seeker under Wine.
#
#   dreamseeker [byond://HOST:PORT]
#
# flake.nix puts this text in a program with Wine and the tools on PATH, and sets WINE_BUILD,
# MESA32 and CA_BUNDLE above it. Run as a file (bash dreamseeker.sh) it uses the machine's own
# wine, curl, unzip and cabextract (and osslsigncode, if installed), and the machine's graphics drivers.
#
# The first run downloads BYOND, Microsoft's Visual C++ runtime and the WebView2 runtime, and
# makes a 32-bit Wine prefix (about three minutes and 1.5 GB). Everything is kept in
# $XDG_DATA_HOME/flake-for-byond (~/.local/share/flake-for-byond): delete it to start again.
#   BYOND_VERSION      the BYOND build (516.1689, the one tested)
#   BYOND_SHA256       its zip's sha256, when BYOND_VERSION is another build
#   DREAMSEEKER_DESKTOP=WxH  runs in a Wine desktop window of that size
#   WINEARCH           win32 unless set. A Wine built only for the new WoW64 mode (WineHQ's
#                      packages) refuses win32: set WINEARCH=win64 there (not tested).
set -euo pipefail
for tool in wine wineserver wineboot curl unzip cabextract; do
	command -v "$tool" >/dev/null || { echo "dreamseeker: $tool is not installed" >&2; exit 1; }
done
WINE_BUILD=${WINE_BUILD:-$(wine --version)}
CA_BUNDLE=${CA_BUNDLE:-/etc/ssl/certs/ca-certificates.crt}
BYOND_VERSION=${BYOND_VERSION:-516.1689}
[ "$BYOND_VERSION" = 516.1689 ] && BYOND_SHA256=71f2c5126acca0740832e72d739282696583095969953bfb840fcc476149ccce
data=${XDG_DATA_HOME:-$HOME/.local/share}/flake-for-byond
byond=$data/byond/$BYOND_VERSION/byond
export WINEARCH=${WINEARCH:-win32} WINEDEBUG=${WINEDEBUG:--all}
export WINEPREFIX=$data/prefix
[ "$WINEARCH" = win32 ] || WINEPREFIX=$data/prefix-$WINEARCH
# Where 32-bit libraries live: syswow64 in a 64-bit prefix
system32=$WINEPREFIX/drive_c/windows/system32
[ "$WINEARCH" = win32 ] || system32=$WINEPREFIX/drive_c/windows/syswow64
say() { printf '[dreamseeker] %s\n' "$*" >&2; }
[ -n "${DISPLAY:-}" ] || { say "no DISPLAY: Dream Seeker needs an X11 or Xwayland display"; exit 1; }

# Wine draws through the machine's own graphics drivers, which a Nix program does not find
# outside NixOS. There, Mesa's (Intel, AMD) come from Nix. NVIDIA's must match the machine's
# kernel module, so they come from the machine through nixGL.
if [ -d /run/opengl-driver-32 ]; then
	# NixOS points only 64-bit programs at NVIDIA's EGL platforms. Without them Wine falls
	# back to Mesa's software renderer.
	if [ -d /run/opengl-driver-32/share/egl/egl_external_platform.d ]; then
		export __EGL_EXTERNAL_PLATFORM_CONFIG_DIRS=${__EGL_EXTERNAL_PLATFORM_CONFIG_DIRS:-/run/opengl-driver-32/share/egl/egl_external_platform.d}
	fi
elif [ -n "${MESA32:-}" ] && [ -z "${__EGL_VENDOR_LIBRARY_FILENAMES:-}${__EGL_VENDOR_LIBRARY_DIRS:-}${LIBGL_DRIVERS_PATH:-}" ]; then
	if [ -e /proc/driver/nvidia/version ]; then
		say "NVIDIA driver found: for the GPU, run this through nixGL:"
		say "  nix run --impure github:nix-community/nixGL -- nix run github:sohfrog/flake-for-byond"
		say "continuing with Mesa, which will render in software"
	fi
	export __EGL_VENDOR_LIBRARY_DIRS=$MESA32/share/glvnd/egl_vendor.d
	export LIBGL_DRIVERS_PATH=$MESA32/lib/dri GBM_BACKENDS_PATH=$MESA32/lib/gbm
	export LD_LIBRARY_PATH=$MESA32/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
fi

# fetch FILE URL...: downloads FILE from the first URL that answers, once
fetch() {
	local file=$1 url; shift
	[ -s "$file" ] && return 0
	mkdir -p "$(dirname "$file")"
	for url; do
		curl -fL --progress-bar -A 'Mozilla/5.0' -o "$file.part" "$url" && mv "$file.part" "$file" && return 0
	done
	rm -f "$file.part"; say "could not download $file"; exit 1
}
# microsoft NAME URL: one of Microsoft's installers, downloaded over HTTPS, with its Authenticode
# signature checked where osslsigncode is installed
microsoft() {
	local file=$data/downloads/$1 out cur calc
	fetch "$file" "$2"
	installer=$file
	if ! command -v osslsigncode >/dev/null; then
		say "osslsigncode is not installed: not checking Microsoft's signature on $1"
		return 0
	fi
	out=$(osslsigncode verify -in "$file" -CAfile "$CA_BUNDLE" 2>&1 || true)
	cur=$(sed -n 's/^Current message digest *: *//p' <<<"$out" | head -1)
	calc=$(sed -n 's/^Calculated message digest *: *//p' <<<"$out" | head -1)
	if [ -z "$cur" ] || [ "$cur" != "$calc" ] || ! grep -qE 'Subject: .*O=Microsoft Corporation' <<<"$out"; then
		rm -f "$file"; say "$1 is not signed by Microsoft: removed"; exit 1
	fi
}

if [ ! -f "$byond/bin/dreamseeker.exe" ]; then
	[ -n "${BYOND_SHA256:-}" ] || { say "set BYOND_SHA256 to the sha256 of ${BYOND_VERSION}_byond.zip"; exit 1; }
	zip=$data/downloads/${BYOND_VERSION}_byond.zip
	say "downloading BYOND $BYOND_VERSION"
	fetch "$zip" "https://www.byond.com/download/build/${BYOND_VERSION%%.*}/${BYOND_VERSION}_byond.zip" \
		"https://spacestation13.github.io/byond-builds/${BYOND_VERSION%%.*}/${BYOND_VERSION}_byond.zip"
	echo "$BYOND_SHA256  $zip" | sha256sum -c --quiet || { rm -f "$zip"; say "wrong sha256: removed"; exit 1; }
	mkdir -p "$data/byond/$BYOND_VERSION"
	unzip -q -o "$zip" -d "$data/byond/$BYOND_VERSION"
fi

# The prefix. Only what Dream Seeker was found to need on Wine 11.21:
if [ ! -f "$WINEPREFIX/system.reg" ]; then
	say "creating the Wine prefix $WINEPREFIX"
	mkdir -p "$WINEPREFIX"
	# (no Mono or Gecko: Wine would stop and ask to download them)
	WINEDLLOVERRIDES="mscoree,mshtml=" wineboot -i
	wineserver -w
	echo "$WINE_BUILD" > "$WINEPREFIX/.wine-build"
elif [ "$(cat "$WINEPREFIX/.wine-build" 2>/dev/null)" != "$WINE_BUILD" ]; then
	# Wine updates a prefix when its own files are newer, and every file in the Nix store has
	# the same date. A prefix left behind lacks the new Wine's libraries, and WebView2 crashes.
	say "updating the Wine prefix for $(wine --version)"
	WINEDLLOVERRIDES="mscoree,mshtml=" wineboot -u
	wineserver -w
	echo "$WINE_BUILD" > "$WINEPREFIX/.wine-build"
fi
# 1. The Visual C++ runtime: BYOND needs mfc140u.dll, which Wine does not have
if [ ! -f "$system32/mfc140u.dll" ]; then
	microsoft vc_redist.x86.exe https://aka.ms/vs/17/release/vc_redist.x86.exe
	say "installing the Visual C++ runtime"
	wine "$installer" /install /quiet /norestart || [ $? = 3010 ]
	wineserver -w
fi
# 2. Microsoft's Direct3D shader libraries, which BYOND ships: with Wine's own the map is drawn
#    dark and in the wrong colours. The names are lower case, or Wine keeps its own file.
if [ ! -f "$system32/.microsoft-shaders" ]; then
	say "installing Microsoft's Direct3D shader libraries"
	cabs=$(mktemp -d)
	cabextract -q -d "$cabs" "$byond/directx/Jun2010_d3dx9_43_x86.cab" "$byond/directx/Jun2010_D3DCompiler_43_x86.cab"
	cp "$cabs/d3dx9_43.dll" "$system32/d3dx9_43.dll"
	cp "$cabs/D3DCompiler_43.dll" "$system32/d3dcompiler_43.dll"
	rm -rf "$cabs"
	for library in d3dx9_43 d3dcompiler_43; do
		wine reg add 'HKCU\Software\Wine\DllOverrides' /v "$library" /d native,builtin /f >/dev/null
	done
	touch "$system32/.microsoft-shaders"
fi
# 3. The WebView2 runtime: BYOND 516 shows its panels (chat, the status panel, tgui) in it.
#    The 32-bit runtime in a 32-bit prefix. In a 64-bit prefix the 32-bit runtime dies under
#    Wine's WoW64 mode, so the 64-bit one, which 32-bit Dream Seeker can use as well.
webview_installed() { ls "$WINEPREFIX/drive_c/Program Files"*/Microsoft/EdgeWebView/Application/*/msedgewebview2.exe >/dev/null 2>&1; }
if [ "$WINEARCH" = win32 ]; then webview=X86 link=2099617; else webview=X64 link=2124701; fi
if [ "$WINEARCH" = win32 ] && webview_installed; then touch "$WINEPREFIX/.webview2-X86"; fi
if [ ! -f "$WINEPREFIX/.webview2-$webview" ]; then
	if webview_installed; then
		say "this prefix has the 32-bit WebView2 runtime, which does not run here. Delete it and run again:"
		say "  rm -rf $WINEPREFIX"
		exit 1
	fi
	microsoft "MicrosoftEdgeWebView2RuntimeInstaller$webview.exe" "https://go.microsoft.com/fwlink/?linkid=$link"
	say "installing the WebView2 runtime (about two minutes)"
	wine "$installer" /silent /install
	# Wine has no DirectComposition: with it WebView2's GPU process crashes over and over.
	# WebView2 under Wine reads its flags from this key only, not from the environment.
	# (in a 64-bit prefix, in both the 64-bit and the 32-bit view of the registry: the
	# runtime is 64-bit and Dream Seeker, which starts it, is 32-bit)
	for view in 64 32; do
		wine reg add 'HKLM\Software\Policies\Microsoft\Edge\WebView2\AdditionalBrowserArguments' \
			/v '*' /t REG_SZ /d '--disable-direct-composition' /f "/reg:$view" >/dev/null
	done
	# The updater the installer leaves running never exits
	wineserver -k || true
	touch "$WINEPREFIX/.webview2-$webview"
fi

# Lets a WebView2 process use more than 2 GB of address space
export WINE_LARGE_ADDRESS_AWARE=1
if [ -n "${DREAMSEEKER_DESKTOP:-}" ]; then
	exec wine explorer "/desktop=byond,$DREAMSEEKER_DESKTOP" "$byond/bin/dreamseeker.exe" "$@"
fi
exec wine "$byond/bin/dreamseeker.exe" "$@"
