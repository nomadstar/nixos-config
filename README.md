# nixos-config

This is the source code of my computing environment: a reproducible, modular
NixOS configuration built on flakes. It's not a dotfiles dump — the goal is
that this repository, plus its [`nvim`](https://github.com/nomadstar/starter)
submodule, is enough to rebuild the machine it describes from a NixOS Live
ISO. Hyprland/Alacritty/waybar/wofi dotfiles used to live in a separate
[`nomadstar/dotfiles`](https://github.com/nomadstar/dotfiles) repo (git
submodule + pinned flake input); they've since been folded directly into
`home/` here, cutting the edit -> push -> re-pin -> rebuild round trip down
to just edit -> rebuild. Full history of the old repo is still on GitHub if
ever needed.

Base: `nixos-unstable`. Desktop: [Hyprland](https://hyprland.org/) on
Wayland, with an i3-inspired keybinding layout and a green-on-black "Matrix"
visual theme across the terminal, GTK apps, wallpaper, and boot.

[Update commands](#updating-this-machine) · [Desktop recovery](#desktop-recovery) · [Keybindings](#hyprland-keybindings)

## Architecture

```
nixos-config/
├── flake.nix / flake.lock   Entry point. Inputs: nixpkgs (nixos-unstable, the
│                             base system), nixpkgs-unstable (rolling, opt-in
│                             per package - see Package freshness below),
│                             home-manager, sops-nix, nvimConfig (personal
│                             Neovim config, see nvim/ below), and three
│                             CLI/IDE-only flakes not
│                             in nixpkgs: claude-code, antigravity-nix (agy
│                             CLI + IDE), fluxcast (packaged from source
│                             in-repo, see modules/core/fluxcast.nix).
├── hosts/
│   ├── desktop/               Host-specific: hostname, timezone, locale, hardware
│   │   ├── default.nix        (disk UUIDs), and the home-manager wiring for this host.
│   │   ├── hardware-configuration.nix
│   │   └── home.nix
│   ├── laptop/                 Same shape as desktop/.
│   └── oh-my-posh-matrix.json  Shared bash prompt theme (see hosts/*/home.nix).
├── modules/
│   ├── core/                 Shared across all hosts.
│   │   ├── nix.nix           experimental-features (flakes, nix-command)
│   │   ├── boot.nix          GRUB (green/black Matrix colors) / Plymouth / UEFI / os-prober
│   │   ├── networking.nix    NetworkManager, sshd
│   │   ├── users.nix         user account
│   │   ├── packages.nix      base CLI + diagnostics tools, office/chat/remote-desktop
│   │   │                      apps (incl. nemo, gvfs, wpsoffice, discord/vesktop,
│   │   │                      wayvnc/tigervnc, obs-studio, fluxcast)
│   │   ├── fonts.nix         Nerd Fonts (JetBrainsMono + symbols-only)
│   │   ├── secrets.nix       sops-nix wiring
│   │   └── fluxcast.nix      Packages fluxcast + its missing PyPI dep (upnpclient)
│   │                          from source (not in nixpkgs); wraps in the
│   │                          gstreamer/ffmpeg/wf-recorder runtime deps its WFD
│   │                          path shells out to, and grants the
│   │                          `networkmanager` group read access to
│   │                          wpa_supplicant over D-Bus (NixOS's default
│   │                          policy there is root-only)
│   └── desktop/               Shared desktop-environment modules.
│       ├── hyprland.nix      compositor + Wayland utils
│       ├── waybar.nix
│       ├── regreet.nix       greetd + ReGreet (graphical login), pinned to a
│       │                      single output via a throwaway sway session (see
│       │                      below - cage can't do this)
│       ├── matrix-cursors.nix Green cursor theme, built by recoloring
│       │                      capitaine-cursors' SVGs before the normal build
│       ├── monitors.nix      host-specific NixOS-level monitor hook (currently a
│       │                      no-op; actual monitor layout lives in
│       │                      home/hypr/monitors.conf, applied via Home Manager)
│       ├── hypremoji.nix     HyprEmoji package wiring (see hypremoji/)
│       └── hypremoji/        Source-built package (not in nixpkgs): package.nix
│                              + a vendored Cargo.lock (upstream doesn't ship one)
├── secrets/
│   └── secrets.yaml          sops-encrypted. Safe to be public - see Secrets below.
├── .sops.yaml                 sops creation rules (public age keys only)
├── home/                      Hyprland, Alacritty, waybar, wofi, hyprpaper,
│                              nwg-displays configs + the generated Matrix
│                              wallpaper, applied via Home Manager. A plain
│                              directory tracked directly in this repo
│                              (formerly a separate `nomadstar/dotfiles`
│                              repo/submodule - folded in, see below).
├── nvim/                      git submodule -> a personal NvChad-based Neovim
│                              config, copied into ~/.config/nvim from
│                              the `nvimConfig` flake input.
└── assets/                    grub/, regreet/, wallpapers/ - originally
                                planned as theming asset directories; the
                                Matrix theme ended up living in modules/core/
                                boot.nix (GRUB colors, raw config) and home/
                                (wallpaper, regreet reads GTK dconf settings
                                instead) rather than here, so these are
                                currently just placeholder READMEs.
```

Common configuration lives in `modules/`; anything host-specific (disk UUIDs,
hostname, monitor layout) lives under `hosts/<name>/`. Adding a second machine
means adding `hosts/<name>/` and a matching `nixosConfigurations.<name>` in
`flake.nix` - it reuses every shared module as-is, as `laptop` now does.

### `nvim/` editing workflow (submodule + pinned flake input)

`nvim/` is a **separate git repository**, checked out as a submodule for
convenience but pulled reproducibly as its own flake input (`nvimConfig`)
pinned to a specific commit in `flake.lock`. This means editing files inside
`nvim/` locally has **no effect** on a rebuild until you:

1. Commit and push inside `nvim/` first.
2. From the repo root, run `nix flake lock --update-input nvimConfig` to
   bump the pin to the commit you just pushed.
3. Commit the resulting `flake.lock` change here, in `nixos-config`.
4. `sudo nixos-rebuild switch --flake .#<host>`.

Skipping step 1-2 and rebuilding will silently keep using whatever commit was
last pinned - this has bitten this exact workflow before.

`home/` (Hyprland, Alacritty, waybar, wofi, ...) used to need this same
dance when it was a separate `dotfiles` repo/flake input. It's now a plain
directory tracked directly in this repo, so editing e.g.
[`home/hypr/hyprland.lua`](home/hypr/hyprland.lua) and running
`./actualizar --comprobar --aplicar` on the desktop is enough. On the laptop,
append `--host laptop`. Local edits do not require a separate push or lock update.

## Supported hosts

| Host | Status | Notes |
|---|---|---|
| `desktop` | Active, daily driver | UEFI, GRUB (os-prober enabled for a dual-boot Windows install), NVMe root, separate ext4 `/home` disk |
| `laptop` | Active | Victus by HP Gaming Laptop 15-fa1xxx, Intel i5-12450H + NVIDIA RTX 2050 (Ampere, GA107) hybrid graphics, single ext4 root |

## Keeping both hosts in sync

There's no separate "sync" step to run - `desktop` and `laptop` already
share every file under `modules/` and `home/` (and the `nvim/` submodule)
as-is. A change made and pushed while sitting at one machine becomes
available to the other the moment it pulls this repo. What's genuinely
per-host and
*never* carries over: `hosts/<name>/hardware-configuration.nix`, disk
layout, and which GPU-specific devShell variant applies (`ai` vs
`ai-laptop`) - everything else in `modules/core`/`modules/desktop` is
identical for both on purpose.

To bring changes made on one machine over to the other:

```sh
# on the machine you DIDN'T edit on:
cd nixos-config
git pull
git submodule update --init --recursive   # only needed if you'll edit nvim/
                                           # locally too - the build itself resolves
                                           # it from flake.lock, not the checkout
sudo nixos-rebuild build --flake .#<this-host>   # verify first
sudo nixos-rebuild switch --flake .#<this-host>
```

If what changed lives in `nvim/` (not just `nixos-config`/`home/` itself), a
plain `git pull` here is enough - those commits are already referenced by
`flake.lock`, which travels with the normal `git pull`. You only need the
push-then-repin dance from the section above when you're the one making the
`nvim/` edit in the first place.

## Updating this machine

Interactive Bash terminals show Fastfetch followed by **“Recuerda los comandos de actualización programados:”**. The reminder runs no updates.
Home Manager generates `~/.bashrc` from [desktop](hosts/desktop/home.nix)
or [laptop](hosts/laptop/home.nix) settings. Edit `programs.bash.initExtra`
there to change the message. Scripts and non-interactive shells stay quiet.

These commands work from any directory. **On the laptop, add `--host laptop`
to every command.** Its terminal reminder already includes that flag.

| Command | What it does |
| --- | --- |
| `~/nixos-config/actualizar` | Refresh selected application inputs and validate the build. |
| `~/nixos-config/actualizar --todo` | Refresh all flake inputs and pinned releases, then build every devShell and the selected host. |
| `~/nixos-config/actualizar --comprobar` | Validate the current checkout without updating dependencies. |
| `~/nixos-config/actualizar --comprobar --aplicar` | Rebuild the reviewed checkout and activate it with sudo. |
| `~/nixos-config/actualizar --restaurar ID` | Restore a backup by its printed ID and validate it. |

### Review before activation

Start with the first command for routine updates. It refreshes
`antigravity-nix`, `claude-code`, `comfyui-nix`, `nvimConfig`, `omdrop-owl`,
and `windscribe`. Both Nixpkgs inputs and Home Manager stay locked.
Use `--todo` periodically for system and security updates, including Hyprland,
GTK and ReGreet. It refreshes Codex, both Ollama builds, Orca, SONE,
codebase-memory-mcp and HyprEmoji, then runs `nix flake update --refresh`
in this repository only. Independent project flakes keep their own lockfiles.

**Full laptop update and review**

```sh
~/nixos-config/actualizar --host laptop --todo
git -C ~/nixos-config diff
```

`--host` selects the NixOS system. On either host, `--todo` discovers and
builds all outputs under `devShells.x86_64-linux`, including both GPU
variants. Allow time and disk space for the first build. Nix builds the
shell dependencies without running interactive shell hooks. Open a fresh
shell to pick up the new binaries. For example, check the laptop CLI with
`nix develop ~/nixos-config#ai-laptop --command codex --version`.

After reviewing the diff, run
`~/nixos-config/actualizar --host laptop --comprobar --aplicar` to activate
the system. This step reuses the selected versions and skips the full
devShell build. Follow any reboot instructions printed by the script.

The [script](actualizar) builds NixOS, checks the Lua configuration with
the candidate Hyprland binary and prints the package differences against
the running system. Review those and `git -C ~/nixos-config diff` before
running the activation command. Activation builds from the files on disk,
so review any edits made between the two steps. A build cannot test login
on physical monitors.

Add `--perfiles` to the activation command only if you also want to upgrade
the user profile and Orca in the global profile. Run
`~/nixos-config/actualizar --help` for all options.

### Recovering an update

Before updating or restoring, the script backs up `flake.nix`, `flake.lock`,
`modules/core/ollama-bin.nix`, `modules/desktop/hypremoji/package.nix` and
its adjacent `Cargo.lock`. Restoring a backup created before Ollama was
included leaves the current Ollama package definition in place.
Find the backup ID in the command output or list saved directories with
`ls "${XDG_STATE_HOME:-$HOME/.local/state}/nixos-config/actualizar"`.

Update and validation failures restore those files automatically. A manual
restore first saves a fresh backup, then overwrites later edits to the
files in the selected backup. Activation remains a separate step. For a failure **after activation**, use the
[system rollback instructions](#rebuilding-this-machine). Nix profiles have
their own generation histories.

## Rebuilding this machine

```sh
git clone --recurse-submodules https://github.com/nomadstar/nixos-config.git
cd nixos-config
sudo nixos-rebuild build --flake .#desktop   # build only, verify it succeeds
sudo nixos-rebuild switch --flake .#desktop  # only after build succeeds
```

If you cloned without `--recurse-submodules`, run `git submodule update --init`
before building.

**After every `switch`**, check that Home Manager's own activation actually
succeeded - `nixos-rebuild switch` can print "Done" for the system-level part
while `home-manager-<user>.service` fails separately (most commonly: a
pre-existing plain file sitting where Home Manager wants to place a symlink).
`systemctl status home-manager-nanixtus.service` should end in
`status=0/SUCCESS`; if not, back up (don't delete) the conflicting path it
names and re-run `systemctl restart home-manager-nanixtus.service` (a NixOS-
provided polkit rule lets the owning user do this without `sudo`). Some
autostarted user processes (`waybar`, `hyprpaper`) also don't pick up a new
generation on their own - kill and relaunch them after a switch if they still
look stale.

**If a switch leaves Hyprland (or anything else) crash-looping**,
`sudo nixos-rebuild switch --rollback` reactivates the previous generation
immediately, without a reboot. GRUB also lists every generation as a separate
boot entry if you can't get a shell at all. Hyprland writes a crash report to
`~/.cache/hyprland/hyprlandCrashReport*.txt`; running
`WLR_BACKENDS=headless Hyprland --config <path>` reproduces most config-time
crashes (bad plugin, malformed config value) without a real display, which is
how the `hyprexpo` plugin crash below was actually diagnosed.

## Installing on new hardware from a NixOS Live ISO

```sh
# partition + format disks, mount at /mnt, then:
git clone --recurse-submodules https://github.com/nomadstar/nixos-config.git /mnt/etc/nixos-config
nixos-install --flake /mnt/etc/nixos-config#desktop
```

You will need a `hosts/<name>/hardware-configuration.nix` matching the actual
target hardware - either reuse an existing one if the hardware matches, or run
`nixos-generate-config` on the target and drop the result in before installing.

## Optional devShells

Run these examples from `~/nixos-config`. Both AI shells include Codex,
OpenCode, Claude Code, Antigravity CLI, Orca, Ollama and the Hermes launchers.

```sh
nix develop .#ai         # Desktop, AMD ROCm and GPU diagnostics
nix develop .#ai-laptop  # Laptop, NVIDIA CUDA toolkit and nvcc
nix develop .#developer  # .NET SDK + VS Code + Antigravity IDE - GUI editors, kept out of
                          # both the base system and the ai shell since they're
                          # heavy and only needed on demand
nix develop .#pentest    # nmap, wireshark, gobuster, hydra, sqlmap, netcat
nix develop .#sdr        # rtl-sdr, gqrx, gnuradio
```

Leaving a shell restores the previous environment. User data such as Hermes
settings and models downloaded by the Ollama service persists across sessions.

### Codex and Hermes

`--todo` pins the official Codex Linux package and its SHA-256 hash in
[flake.nix](flake.nix). The build checks that `codex --version` matches
the pinned release. To check it without entering either AI shell, run
`nix run ~/nixos-config#codex -- --version`.

Hermes manages its own installation and updates. On each machine, the
launcher looks for `~/.hermes/hermes-agent/.hermes/bin/hermes`, then
`~/.hermes/hermes-agent/.venv/bin/hermes`, then `~/.local/bin/hermes`.
If none exists, follow the [Hermes installation guide](https://hermes-agent.nousresearch.com/docs/getting-started/quickstart).
Run `hermes --version` and `hermes doctor` in the matching AI shell.

Use `hermes` for the user's configured provider. Use `hermes-ollama` to
start a chat through `http://127.0.0.1:11434/v1` for that session. The
launcher passes through extra chat arguments and keeps the usual tools.
It defaults to `qwen3.5:0.8b`. Check which models the local service has
before pulling one.

```sh
systemctl is-active ollama
ollama list
ollama pull qwen3.5:0.8b  # Only needed if missing
hermes-ollama
```

With Hermes installed and Ollama running, launch directly from any directory
without loading the development toolchain.

```sh
nix run ~/nixos-config#hermes-ollama
```

To use another installed model, set `HERMES_OLLAMA_MODEL` to the exact
name from `ollama list` for that invocation. The laptop's local Hermes
configuration also selects Ollama for regular chats. Its settings and
Orca integration live in `~/.hermes/config.yaml` and stay local to that host.

### Orca

The AI dev shells include `orca` (desktop app; the Linux build ships as a
self-contained AppImage - `orca-linux.AppImage` from the
[stablyai/orca releases](https://github.com/stablyai/orca)) - the
[Orca](https://www.onorca.dev/) agent development environment. Orca runs AI
coding agents (Claude Code, Codex, OpenCode, Cursor CLI, ...) side by side in
isolated git worktrees, each with its own agent terminal and browser tab.

```sh
nix develop .#ai
orca
```

**Checking unexpected project files.** In the affected worktree, run
`git ls-files -- .gitignore .mcp.json` to identify tracked files and
`git status --short --ignored -- .gitignore .mcp.json` to check local changes.
This repository tracks both files. On 2026-12-18, importing an empty
repository and creating an empty Orca worktree on the laptop produced
neither file. The reported automatic generation remains unresolved.
No automation was disabled.

### GPU compatibility

| Host | AI shell | GPU | Ollama package |
| --- | --- | --- | --- |
| Laptop | `ai-laptop` | GeForce RTX 2050 | `ollama-cuda-bin` |
| Desktop | `ai` | Radeon RX 9060 XT | `ollama-rocm-bin` |

The [NixOS service](modules/core/ollama.nix) selects the backend from the
host hardware profile, checks for GPU devices and rejects CPU-only startup.
It requests a context length of 65,536 tokens. The [package definition](modules/core/ollama-bin.nix)
uses precompiled Linux binaries from Ollama and adapts their libraries for
NixOS. The ROCm build also includes the upstream ROCm archive. The CUDA
development toolkit in `ai-laptop` has separate build dependencies.

While a model is loaded, check the processor column, context and backend.

```sh
ollama ps
journalctl -u ollama -b --no-pager | grep -Ei 'inference compute|offloaded|flash.att|KV buffer'
```

**Laptop test on 2026-12-18.** Codex 0.179.0 ran in `ai-laptop`. Hermes
1.0.7 reached Ollama 0.40.22 with `qwen3.5:0.8b`. Ollama reported 26/26
layers on CUDA, 100% GPU placement and a 65,536-token context. Flash
Attention activated automatically. The FP16 KV cache used 128 MiB.
TurboQuant was not enabled. These measurements apply to that model and
release. The desktop ROCm configuration was evaluated in Nix and still
needs a hardware test.

### Package freshness

The system follows `nixos-unstable` through the `nixpkgs` input. Selected
packages use the separate `nixpkgs-unstable` input via `pkgsUnstable`.
Both channels move independently. [`flake.lock`](flake.lock) records their
exact revisions. See [Updating this machine](#updating-this-machine) for
the difference between selected application updates and a full refresh.

## Matrix theme

Green-on-black, applied consistently rather than in just one place:

- **Terminal**: `home/alacritty/alacritty.toml` - a full green-family
  `[colors]` palette.
- **Shell prompt**: `programs.oh-my-posh` in `hosts/*/home.nix`, themed from
  `hosts/oh-my-posh-matrix.json`.
- **Cursor**: `modules/desktop/matrix-cursors.nix` recolors
  `capitaine-cursors`' source SVGs (white -> `#00ff41`, blue accent -> same)
  before its normal inkscape+xcursorgen build, rather than hand-drawing a
  cursor theme from scratch.
- **GTK/libadwaita apps** (regreet, nemo, ...): `dconf.settings` in
  `hosts/*/home.nix` sets `color-scheme = "prefer-dark"` and
  `accent-color = "green"`. Needs `programs.dconf.enable` at the NixOS level
  (not on by default outside GNOME).
- **Wallpaper**: `home/wallpapers/matrix.png`, a generated green code-rain
  image, set via `hyprpaper` (`home/hypr/hyprpaper.conf`,
  the `hyprland.start` handler in `hyprland.lua`).
- **Window borders**: `col.active_border`/`col.inactive_border` in
  the `general.col` table in `hyprland.lua`.
- **Waybar**: `home/waybar/style.css` - dark translucent bar, green
  borders/text, glowing active workspace.
- **Wofi** (`SUPER+D` launcher): `home/wofi/{config,style.css}` - was running
  on unstyled package defaults before, now matches everything else.
- **Boot**: GRUB menu colors (`boot.loader.grub.extraConfig` in
  `modules/core/boot.nix`, since NixOS has no dedicated option for this) and
  Plymouth enabled with a plain dark built-in theme. A real animated
  code-rain boot splash would need a hand-built Plymouth theme (script +
  frame assets) - out of scope for now, tracked in the roadmap.

## Desktop recovery

### KWallet and GPG on the desktop

The [desktop wallet module](hosts/desktop/kwallet.nix) uses KDE's
`ksecretd` for Secret Service and KWallet Manager for the graphical interface.
The laptop still uses KeePassXC. Choose GPG when creating a desktop wallet.
Pinentry asks for the private key passphrase when needed. Browser extensions
that communicate directly with KeePassXC require separate configuration.

Check the active provider and your encryption keys after signing in.

```sh
busctl --user status org.freedesktop.secrets | head
gpg --list-secret-keys --keyid-format long
gpg --fingerprint
```

Keep a protected offline backup of the private key and wallet files before
reinstalling. Secret Service attributes can include account metadata. Keep
the entire `~/.local/share/kwalletd/` directory private. A public key can be
published after reviewing its identities. It cannot restore the private
key, even with the passphrase. Never commit private keys, revocation
certificates, KDBX files or wallet data.

### Writable application settings

Both hosts use [the shared Home Manager module](hosts/writable-config.nix)
to install writable preferences for nwg-displays, Hyprland, Hyprpaper,
HyprEmoji, Alacritty, Waybar, Wofi, Mako, Neovim, Oh My Posh and desktop
file associations. This allows applications to save settings such as
`nwg-displays/config`, `hypr/workspaces.conf` and `nvim/lazy-lock.json`.

At activation, [the installer](hosts/writable-config.py) updates files that
still match the previous defaults. It preserves local edits and stores the
latest defaults in `~/.local/state/desktop-defaults/`. Compare a local file
with its counterpart there before merging changes. New upstream defaults
can leave obsolete local files behind. Review those manually, especially
when removing Neovim plugins. Security policies and static assets remain
managed by Nix.

### Hyprland opens with default settings

On this machine Hyprland 0.57.2 generated a default Lua file while the old
`hyprland.conf` was still present. Home Manager now installs
[`hyprland.lua`](home/hypr/hyprland.lua) for both hosts. It reads the layout
saved by nwg-displays in `~/.config/hypr/monitors.conf` on reload.

Run these checks inside the graphical session.

```sh
readlink -f ~/.config/hypr/hyprland.lua
Hyprland --verify-config -c "$HOME/.config/hypr/hyprland.lua"
hyprctl configerrors
hyprctl monitors
hyprctl getoption input:kb_layout
```

Check for `latam` and the expected monitor rotation. A valid default file can
pass syntax checks, so also verify the file path and your shortcuts.

### ReGreet freezes or displays a distorted login screen

Press Ctrl+Alt+F2 to open a text console and sign in. Inspect the current boot
and the latest ReGreet messages before changing anything.

```sh
journalctl -b -u greetd --no-pager
journalctl -b -t systemd-coredump --no-pager | grep -A8 'Stack trace of thread'
tail -n 30 /var/log/regreet/log
```

Two separate failures were confirmed on the desktop. The clock panicked on
a stray percent sign. Its corrected format is `%A, %d %B %H:%M`. GTK 4.24.1
also crashed in `gdk_vulkan_context_begin_frame`. The [ReGreet module](modules/desktop/regreet.nix)
sets `GSK_RENDERER=cairo` and `GDK_DISABLE=vulkan` for ReGreet alone.
Hyprland and applications keep their normal GPU settings. The login screen
runs under Sway with a Latin American keyboard layout.

If you need to restart `greetd`, save your work and sign out of graphical
sessions first. Running `sudo systemctl restart greetd` can terminate them.
Return to the login screen with Ctrl+Alt+F1.

## Hyprland keybindings

i3-inspired, not a full port:

- `SUPER + arrows` - move focus between windows.
- `SUPER + SHIFT + arrows` - move the *active window* within the layout
  (the i3-style piece that was missing before - previously the only way to
  reposition a window was dragging it with the mouse).
- `SUPER + D` - app launcher (wofi, Matrix-themed).
- `SUPER + .` - HyprEmoji picker.
- `SUPER + Enter` opens Alacritty. `SUPER + W` opens Nemo.
- `SUPER + Q` closes the active window. `SUPER + F` toggles fullscreen.
- `SUPER + R` enters resize mode. Use arrows or H/J/K/L, then Escape or Enter.
- `SUPER + SHIFT + R` reloads Hyprland and signals Waybar to reload.
  Use this after saving a new monitor layout.

**Known-broken, do not re-add without checking first**: `SUPER + TAB` was
briefly bound to a `hyprexpo` window-overview plugin
(`hyprlandPlugins.hyprexpo` from nixpkgs). That build of hyprexpo crashes
Hyprland 0.52.2 on plugin load - `std::out_of_range` inside Hyprlang's own
config parser, thrown before any of this repo's plugin config is even read -
confirmed with a headless Hyprland run, not a config mistake on this repo's
side. Fully reverted (`hyprland.conf`, and the per-host `nix-plugins.conf`
generation that supplied the plugin's Nix store path). No overview binding
exists right now; re-evaluate once nixpkgs' packaging catches up, or look at
pinning a matching hyprexpo/Hyprland pair by hand.

## Remote access & casting

- **VNC**: `wayvnc` (server, autostarted by the `hyprland.start` handler in `hyprland.lua`;
  no password configured - fine on a trusted LAN, set one in
  `~/.config/wayvnc/config` before exposing it further) and `tigervnc`
  (`vncviewer`, for connecting *out* to other VNC servers).
- **Wireless display casting** (Miracast/WFD, DLNA, Chromecast) via
  `fluxcast` - not in nixpkgs, packaged from source in
  `modules/core/fluxcast.nix` (including `upnpclient`, one of its PyPI
  dependencies, which also isn't packaged). Beta, single-maintainer upstream
  project - run `fluxcast --doctor` first on any given machine to see what's
  actually usable there before relying on it. Nothing about this repo
  auto-starts it or touches firewall config.

## Secrets

Real secrets (Wi-Fi credentials, API keys, VPN configs) are managed with
[sops-nix](https://github.com/Mic92/sops-nix) and encrypted with
[age](https://github.com/FiloSottile/age), so `secrets/secrets.yaml` is safe
to publish: it's ciphertext. Decryption on the target machine reuses its
existing SSH host key (`/etc/ssh/ssh_host_ed25519_key`) - no separate key file
is generated or stored anywhere, in this repo or otherwise.

**What is genuinely never committed here:** plaintext passwords, password
hashes, private SSH/GPG/TLS keys, GitHub/API tokens, Wi-Fi PSKs, VPN secrets,
cookies, or browser profile data. `.gitignore` blocks common raw-key file
patterns as a backstop, but the real guarantee is that nothing plaintext-secret
is ever staged in the first place.

**What *is* published and is not a secret, just worth knowing about:**
filesystem UUIDs in `hosts/desktop/hardware-configuration.nix` (identify these
specific disks, not credentials), and the hostname/username
(`nanixos` / `nanixtus`).

## Known gaps (pre-existing, preserved intentionally during migration)

Carried over as-is from the working system rather than silently "fixed" during
the migration, per a preserve-behavior-first policy:

- `home/hypr/workspaces.conf` exists but is empty/unused.
- Hyprland keybindings are close to, but not a full match for, an i3 mental
  model yet (window movement is direction-based via `movewindow`, not
  `H/J/K/L`).

## Status / roadmap

- [x] Flake conversion of the working configuration (`modules/core`,
      `modules/desktop`, `hosts/desktop`)
- [x] Home Manager managing Hyprland/Alacritty/nwg-displays/waybar/wofi from
      `home/`, and a personal Neovim config from `nvim/`
- [x] sops-nix encrypted secrets pipeline (scaffolded, one demo value)
- [x] `ai` / `developer` / `pentest` / `sdr` devShells
- [x] `monitors.conf` read by `hyprland.lua` (nwg-displays layout
      actually applies)
- [x] `laptop` host (Victus 15-fa1xxx, Intel + NVIDIA RTX 2050 hybrid
      graphics) - reuses `modules/core`/`modules/desktop` as-is; its own
      `ai-laptop` devShell added
- [x] Nerd Fonts (`modules/core/fonts.nix`: JetBrainsMono + symbols-only),
      shared by both hosts
- [x] `nemo` (`modules/core/packages.nix`, with `services.gvfs.enable` for
      trash/mounts) - the `SUPER+W` keybinding now resolves to a real binary
- [x] HyprEmoji (`modules/desktop/hypremoji.nix`, built from source - not in
      nixpkgs) - `SUPER+.` opens it, keybind/window rules sourced from the
      `home/` dotfiles the same way `monitors.conf` is
- [x] `claude` (Claude Code CLI), `opencode`, and `agy` (Antigravity CLI)
      added to the `ai`/`ai-laptop` devShells; VS Code + Antigravity IDE in
      a new `.#developer` devShell
- [x] Waybar: real Hyprland config (`home/waybar/`) replacing the nixpkgs
      Sway example, whose missing `FontAwesome` font was why icons weren't
      showing at all - now themed, plus window title and disk/network
      bandwidth modules
- [x] regreet pinned to a single physical output (`DP-1`) instead of
      spanning every monitor - cage can't do this, so regreet now runs under
      a throwaway sway session instead (`modules/desktop/regreet.nix`)
- [x] Matrix theme (terminal, cursor, GTK accent, wallpaper, waybar, wofi,
      GRUB) - see dedicated section above
- [x] i3-style `SUPER+SHIFT+arrows` window movement (focus movement via
      plain `SUPER+arrows` already existed)
- [x] Wofi: custom Matrix-themed config (`home/wofi/`), was on package
      defaults before
- [x] GRUB theming (green/black); Plymouth enabled with a plain dark theme
      (no custom animation yet, see gap below)
- [x] Remote desktop (`wayvnc` + `tigervnc`), office suite (`wpsoffice`),
      chat (`discord` + `vesktop`), screen recording (`obs-studio`),
      wireless display casting (`fluxcast`, packaged from source)
- [x] Unified `home/` from a separate `dotfiles` repo (git submodule +
      pinned flake input) into a plain directory tracked directly in this
      repo - removes the edit -> push -> re-pin -> rebuild round trip that
      previously made local Hyprland/waybar/etc. edits silently not apply
- [ ] Fix remaining known gaps above (dead workspaces.conf)
- [ ] Full i3-style `H/J/K/L` focus and window-movement keybindings (arrow
      keys work today)
- [ ] Hyprland window-overview binding - reverted after the packaged
      `hyprexpo` plugin turned out to crash this Hyprland version on load;
      see the keybindings section above before touching this again
- [ ] A real animated Plymouth boot theme (currently just a plain dark
      built-in one - a code-rain animation needs a hand-built theme, script
      + frames)
- [ ] `assets/` (grub/, regreet/, wallpapers/) is now stale placeholder
      READMEs - the theming that landed lives in `modules/core/boot.nix` and
      `home/` instead; either populate these directories for real or remove
      them
- [ ] `laptop`'s age key was added to `.sops.yaml`, but `secrets/secrets.yaml`
      itself still needs `sops updatekeys` run from a machine that can
      already decrypt it (the desktop) before the laptop can actually read
      `example_secret`
- [x] Verify Hermes and Ollama inference on the laptop with CUDA
- [ ] Verify Hermes and Ollama on the desktop with ROCm using the
      [GPU checks](#gpu-compatibility)
- [ ] Verify PRIME offload for laptop graphics and OpenCL on the desktop
- [ ] `modules/security` (network security, reverse engineering) as an
      opt-in NixOS module, distinct from the ad-hoc `pentest`/`sdr` devShells
      above
- [ ] Recovery/installer ISO generation
