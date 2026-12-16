{ pkgs, ... }:
let
  inherit (pkgs.kdePackages) kwallet kwalletmanager;
  # KWallet 6.33 ships the Secret Service implementation as ksecretd.
  # Hyprland does not run Plasma's startup sequence.
  startWallet = pkgs.writeShellScriptBin "start-desktop-wallet" ''
    ${pkgs.dbus}/bin/dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE
    ${pkgs.systemd}/bin/systemctl --user start --no-block kwallet-expiry.service
    exec ${kwallet}/bin/ksecretd
  '';
in
{
  # GPG-backed wallets use Pinentry. No PAM login password is forwarded.
  programs.gnupg.agent = {
    enable = true;
    pinentryPackage = pkgs.pinentry-qt;
  };
  environment.systemPackages = [
    pkgs.gnupg
    pkgs.pinentry-qt
    pkgs.libsecret
    kwallet
    kwalletmanager
    startWallet
  ];
  systemd.user.services.kwallet-expiry = {
    description = "Check the KWallet GPG key expiry";
    unitConfig.ConditionUser = "nanixtus";
    path = [ pkgs.gnupg pkgs.libnotify ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.python3}/bin/python3 ${./kwallet-expiry.py} ${../../keys/kwallet-public.asc}";
    };
  };
  systemd.user.timers.kwallet-expiry = {
    wantedBy = [ "timers.target" ];
    timerConfig.OnCalendar = "*-*-* 12:00:00";
  };

  services.dbus.packages = [
    kwallet
    (pkgs.writeTextDir "share/dbus-1/services/org.freedesktop.secrets.service" ''
      [D-BUS Service]
      Name=org.freedesktop.secrets
      Exec=${kwallet}/bin/ksecretd
    '')
  ];
}
