{ config, lib, pkgs, codebaseMemoryMcp, ... }:

{
  # The portable upstream binary is pinned by hash in flake.nix.
  # Update it with actualizar --todo to preserve agent registrations.
  environment.systemPackages = [ codebaseMemoryMcp ];

  # Index/database storage explicitly outside /nix/store (immutable, and
  # wiped by garbage collection) - matches upstream's own default
  # (~/.cache/codebase-memory-mcp) exactly, just pinned here so it's
  # documented instead of left as an implicit upstream default that could
  # change.
  environment.sessionVariables.CBM_CACHE_DIR = "$HOME/.cache/codebase-memory-mcp";

  # One-shot registration of this repo with codebase-memory-mcp's own
  # graph store, run once per login - NOT an agent-config write, just
  # populating CBM's local SQLite index (same effect as running
  # `codebase-memory-mcp cli index_repository` by hand once). With
  # upstream's default `auto_watch=true`, any later CBM-connected agent
  # session (see the repo-root .mcp.json) keeps it fresh from there;
  # this only covers the initial registration, so nixos-config is indexed
  # even if no agent session ever connects.
  systemd.user.services.cbm-index-nixos-config = {
    description = "Index nixos-config into codebase-memory-mcp";
    wantedBy = [ "default.target" ];
    unitConfig = {
      # Same fixed clone location assumed elsewhere in this repo (see
      # modules/desktop/devshell-picker.nix) - skip quietly if it isn't
      # there yet (e.g. a fresh install before the first clone).
      ConditionPathExists = "/home/nanixtus/nixos-config";
    };
    environment.CBM_CACHE_DIR = "%h/.cache/codebase-memory-mcp";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${codebaseMemoryMcp}/bin/codebase-memory-mcp cli index_repository --repo-path /home/nanixtus/nixos-config";
    };
  };
}
