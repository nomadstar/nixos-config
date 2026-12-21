{ config, pkgs, windowsIntegration, ... }:

{
  home.username = "nanixtus";
  home.homeDirectory = "/home/nanixtus";

  imports = [ (import ./writable-config.nix { inherit windowsIntegration; }) ];

  xdg.configFile."wallpapers/matrix.png".source = ../home/wallpapers/matrix.png;
  xdg.configFile."containers/policy.json".text = builtins.toJSON {
    default = [{ type = "reject"; }];
    transports = {
      docker."docker.io" = [{ type = "insecureAcceptAnything"; }];
      docker."docker.io/library" = [{ type = "insecureAcceptAnything"; }];
      docker."mcr.microsoft.com" = [{ type = "insecureAcceptAnything"; }];
      docker."docker.io/nvidia" = [{ type = "insecureAcceptAnything"; }];
      docker."nvcr.io/nvidia" = [{ type = "insecureAcceptAnything"; }];
      # Buildah copies cached build results from local container storage.
      containers-storage."" = [{ type = "insecureAcceptAnything"; }];
      docker-daemon."" = [{ type = "insecureAcceptAnything"; }];
    };
  };

  # Dark theme + green accent for GTK4/libadwaita apps (regreet, nemo, ...).
  # Needs `programs.dconf.enable` at the NixOS level (see modules/core) for
  # the dconf/gsettings backend to exist under Hyprland.
  dconf.settings."org/gnome/desktop/interface" = {
    color-scheme = "prefer-dark";
    accent-color = "green";
  };

  # Nemo's "Open in Terminal" (toolbar button + right-click) reads this
  # Cinnamon schema (see modules/core/packages.nix's cinnamon-desktop
  # comment for why that schema needs to be installed at all) instead of
  # $TERMINAL - default is gnome-terminal, which isn't installed here.
  # exec-arg left empty: nemo sets the terminal's cwd itself via spawn, it
  # doesn't need alacritty's `--` option-terminator.
  dconf.settings."org/cinnamon/desktop/applications/terminal" = {
    exec = "alacritty";
    exec-arg = "";
  };

  # Matrix-green cursor (see modules/desktop/matrix-cursors.nix for how the
  # theme itself is built). gtk/x11 here cover GTK apps and XWayland; the
  # Wayland-native cursor Hyprland itself draws is set via `env =` in
  # hyprland.conf instead, since that's what wlroots actually reads.
  home.pointerCursor = {
    enable = true;
    package = pkgs.matrix-cursors;
    name = "matrix-cursors";
    size = 32;
    gtk.enable = true;
    x11.enable = true;
  };

  # Notion as a Chromium "app window" (own window/taskbar entry, no address
  # bar) instead of an Electron wrapper - see modules/core/packages.nix for
  # why notion-app-enhanced was dropped.
  xdg.desktopEntries.notion = {
    name = "Notion";
    genericName = "Notes";
    exec = "chromium --app=https://www.notion.so --name=Notion --class=Notion";
    terminal = false;
    categories = [ "Office" ];
  };

  programs.bash = {
    enable = true;
    initExtra = ''
      if [[ -t 1 && -z ''${BASH_EXECUTION_STRING:-} ]]; then
        if command -v fastfetch >/dev/null; then fastfetch; fi
        echo
        echo 'Recuerda los comandos de actualización programados:'
        echo '  ~/nixos-config/actualizar --detectar              — Detectar hardware sin activar'
        echo '  ~/nixos-config/actualizar --gpg                   — Exportar tus claves GPG públicas a keys/'
        echo '  ~/nixos-config/actualizar                         — Actualizar aplicaciones seleccionadas'
        echo '  ~/nixos-config/actualizar --todo                  — Actualizar todo el flake'
        echo '  ~/nixos-config/actualizar --comprobar             — Verificar sin actualizar'
        echo '  ~/nixos-config/actualizar --comprobar --aplicar   — Activar la configuración revisada'
        echo '  ~/nixos-config/actualizar --restaurar ID          — Recuperar un respaldo'
        echo
      fi

      # Camoufox helper:
      # 1. Purges corrupted/empty addon cache directories (e.g. UBO missing manifest.json)
      #    so Camoufox re-downloads/extracts them without throwing InvalidAddonPath.
      # 2. Provides GITHUB_TOKEN automatically from gh CLI to prevent hitting
      #    GitHub's 60 req/hr unauthenticated rate limit.
      camoufox() {
        local ubo_dir="$HOME/.cache/camoufox/addons/UBO"
        if [ -d "$ubo_dir" ] && [ ! -f "$ubo_dir/manifest.json" ]; then
          rm -rf "$ubo_dir"
        fi

        if [ -z "$GITHUB_TOKEN" ] && command -v gh >/dev/null 2>&1; then
          GITHUB_TOKEN="$(gh auth token 2>/dev/null)" command camoufox "$@"
        else
          command camoufox "$@"
        fi
      }
    '';
  };
  programs.oh-my-posh = {
    enable = true;
    enableBashIntegration = true;
  };

  home.stateVersion = "25.11";

  # Antigravity IDE ships fast builds and isn't in nixpkgs (see flake.nix's
  # antigravity-nix input), so its pin goes stale between manual `nix flake
  # update` runs. This checks daily, bumps just that input, and commits
  # flake.lock if it changed - lock update only, no rebuild. Review and run
  # `~/nixos-config/actualizar --comprobar --aplicar` yourself when you want the new version applied.
  # Requires the linger tmpfiles rule in modules/core/users.nix so the timer
  # fires even when nanixtus isn't logged in.
  systemd.user.services.flake-lock-update-antigravity = {
    Unit = {
      Description = "Update antigravity-nix flake input and commit flake.lock";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = toString (pkgs.writeShellScript "update-antigravity-lock" ''
        set -euo pipefail
        repo="${config.home.homeDirectory}/nixos-config"
        cd "$repo"

        # Don't touch a repo with pending work - just skip this run.
        if ! ${pkgs.git}/bin/git diff --quiet || ! ${pkgs.git}/bin/git diff --cached --quiet; then
          echo "nixos-config has uncommitted changes, skipping flake.lock update"
          exit 0
        fi

        ${pkgs.nix}/bin/nix flake lock --update-input antigravity-nix

        if ! ${pkgs.git}/bin/git diff --quiet -- flake.lock; then
          ${pkgs.git}/bin/git add flake.lock
          ${pkgs.git}/bin/git commit -m "Update flake.lock (antigravity-nix)"
          echo "flake.lock updated and committed - run ~/nixos-config/actualizar --comprobar --aplicar to apply"
        else
          echo "antigravity-nix already up to date"
        fi
      '');
    };
  };

  systemd.user.timers.flake-lock-update-antigravity = {
    Unit.Description = "Daily check for antigravity-nix updates";
    Timer = {
      OnCalendar = "daily";
      RandomizedDelaySec = "1h";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
