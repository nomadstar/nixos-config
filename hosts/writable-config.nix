{ windowsIntegration ? false }:
{ config, lib, pkgs, nvimConfig, ... }:
let
  defaults = [
    "alacritty/alacritty.toml"
    "hypr/hyprland.conf"
    "hypr/hyprland.lua"
    "hypr/hypremoji.conf"
    "hypr/hyprpaper.conf"
    "hypr/monitors.conf"
    "hypr/workspaces.conf"
    "mako/config"
    "nwg-displays/config"
    "waybar/config.jsonc"
    "waybar/style.css"
    "wofi/config"
    "wofi/style.css"
  ];
  sources = lib.genAttrs defaults (name: ../home + "/${name}") // {
    nvim = "${nvimConfig}";
    "oh-my-posh/config.json" = ./oh-my-posh-matrix.json;
    "mimeapps.list" = pkgs.writeText "mimeapps.list" ''
      [Default Applications]
      text/html=firefox.desktop;
      x-scheme-handler/http=firefox.desktop;
      x-scheme-handler/https=firefox.desktop;
      x-scheme-handler/about=firefox.desktop;
      x-scheme-handler/unknown=firefox.desktop;
      x-scheme-handler/claude-cli=claude-code-url-handler.desktop;
      x-scheme-handler/discord=vesktop.desktop;
      ${lib.optionalString windowsIntegration "x-scheme-handler/x-github-desktop-dev-auth=github-desktop.desktop;\nx-scheme-handler/x-github-client=github-desktop.desktop;"}
    '';
  };
  manifest = pkgs.writeText "desktop-defaults.json" (builtins.toJSON sources);
in {
  xdg.mimeApps.enable = false;
  programs.oh-my-posh.configFile = "${config.xdg.configHome}/oh-my-posh/config.json";
  home.activation.writableDesktopConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    run ${pkgs.python3}/bin/python3 ${./writable-config.py} ${manifest} \
      "${config.xdg.configHome}" "${config.xdg.stateHome}/desktop-defaults"
  '';
}
