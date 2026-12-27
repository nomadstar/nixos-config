{ pkgs }:

# Camoufox: anti-detect browser (custom C++-patched Firefox engine +
# Playwright stealth wrapper and PySide6/Qt GUI manager).
# Installed via venv + pip with full native library linkages (GTK3,
# NSS, NSPR, Wayland, X11, OpenGL, ALSA) supplied via LD_LIBRARY_PATH
# and nix-ld so both `camoufox fetch` (downloaded Firefox binary) and
# `camoufox gui` (PySide6 Qt GUI) run out-of-the-box on NixOS.
pkgs.mkShell {
  name = "camoufox-devshell";
  packages = with pkgs; [
    curl
    procps
    nodejs
    yarn
    bun
    pnpm
  ];
  shellHook = ''
    export LD_LIBRARY_PATH="${pkgs.lib.makeLibraryPath (with pkgs; [
      stdenv.cc.cc.lib
      zlib
      zstd
      brotli
      bzip2
      expat
      harfbuzz
      krb5
      libpulseaudio
      speechd
      openssl
      curl
      glib
      gtk3
      pango
      cairo
      gdk-pixbuf
      atk
      at-spi2-atk
      at-spi2-core
      dbus
      libxkbcommon
      libx11
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxrandr
      libxcb
      libxcursor
      libxi
      libxrender
      libxtst
      libxkbfile
      libxcb-util
      libxcb-cursor
      libxcb-image
      libxcb-keysyms
      libxcb-render-util
      libxcb-wm
      mesa
      libglvnd
      libGL
      alsa-lib
      nspr
      nss
      cups
      fontconfig
      freetype
      ffmpeg
      systemd
      libdrm
      wayland
    ])}:''${LD_LIBRARY_PATH:-}"

    # PySide6 / Qt6 platform plugin configuration
    export QT_QPA_PLATFORM="wayland;xcb"

  '';
}
