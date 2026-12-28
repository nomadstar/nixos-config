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
├── flake.nix / flake.lock   System builder, locked inputs and dev shells
├── hosts/
│   ├── default.nix           Common system, mounts and installation policies
│   ├── home.nix              Shared Home Manager configuration
│   └── oh-my-posh-matrix.json
├── modules/
│   ├── hardware/             Inventory, GPU selection and NPU support
│   ├── core/                 Shared by every machine.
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
│       ├── monitors.nix      machine-specific NixOS-level monitor hook (currently a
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

Run `./actualizar --detectar` to inspect the [hardware selection](#hardware-detection)
before building. Both machines use the same commands.

### `nvim/` editing workflow (submodule + pinned flake input)

`nvim/` is a **separate git repository**, checked out as a submodule for
convenience but pulled reproducibly as its own flake input (`nvimConfig`)
pinned to a specific commit in `flake.lock`. This means editing files inside
`nvim/` locally has **no effect** on a rebuild until you:

1. Commit and push inside `nvim/` first.
2. From the repo root, run `nix flake lock --update-input nvimConfig` to
   bump the pin to the commit you just pushed.
3. Commit the resulting `flake.lock` change here, in `nixos-config`.
4. `./actualizar --comprobar --aplicar`.

Skipping step 1-2 and rebuilding will silently keep using whatever commit was
last pinned - this has bitten this exact workflow before.

`home/` (Hyprland, Alacritty, waybar, wofi, ...) used to need this same
dance when it was a separate `dotfiles` repo/flake input. It's now a plain
directory tracked directly in this repo, so editing e.g.
[`home/hypr/hyprland.lua`](home/hypr/hyprland.lua) and running
`./actualizar --comprobar --aplicar` is enough. Local edits do not require
a push or a lock update.

## Hardware detection

Run these commands on the machine that will boot the system.

```sh
cd ~/nixos-config
./actualizar --detectar
./actualizar --comprobar
```

The [detector](modules/hardware/detect_hardware.py) prints the observed
hardware to stderr and the selected settings as JSON to stdout. It uses
the local kernel, PCI devices, DMI chassis, system battery, internal
display connectors and backlight controls. It weighs evidence from weaker
to stronger signals. Chassis, battery, panel and backlight suggest the
form factor. The exact processor model and NPU catalog add model-specific
evidence. PCI IDs, bound drivers and accelerator nodes provide the final
hardware check. A portable chassis alone cannot select a GPU driver.
If the signals disagree, use the numbered prompts to confirm the model
or sticker. Type `q` to cancel. Without an answer the updater cannot
activate an ambiguous selection. Every invocation probes again.

| Evidence | Configuration |
| --- | --- |
| Intel display GPU and NVIDIA dGPU | PRIME offload with measured PCI addresses and CUDA |
| AMD integrated graphics and NVIDIA dGPU | Confirm the offload pair before enabling PRIME |
| Radeon PCI ID `1002:7590` | ROCm, gfx1200 override and the restricted ComfyUI service |
| Intel integrated graphics | Vulkan for Ollama |
| Basic graphics mode | No Ollama service |
| Battery, backlight and internal panel | UPower, brightness controls and greeter output selected independently |

### Neural processing units

The detector checks PCI IDs, driver bindings and Linux accelerator nodes.
The [CPU catalog](modules/hardware/npu-models.json) maps specific models to
vendor specifications. To extend it, add the normalized CPU name and its
specification URL, then run `python3 -B modules/hardware/test_detection.py`.
A catalog match without a visible NPU prompts for firmware confirmation.
A new CPU can still be recognized through its NPU device.

* Intel AI Boost enables the NixOS Intel NPU module, firmware, Level Zero
  and validation tools.
* AMD XDNA enables the kernel driver and Linux firmware. Application
  runtimes such as XRT require separate compatibility checks.
* Run `npu-info` after boot to check accelerator nodes and PCI drivers.
  This command is installed only on systems selected for NPU support.
  Ollama uses the GPU backend independently.

### Installation identity and storage

The updater passes a single JSON inventory to `lib.mkSystem` via
`NANIXOS_HARDWARE` and an impure flake evaluation. The resulting
`nixosConfigurations.nanixos` exists when that inventory is supplied.
Activation uses the exact tested store path. No generated host files
are committed. For a review on another machine, pass a recorded inventory
to the builder and **do not activate** that output there.

There is a single configuration for every machine, so `actualizar` has no
`--host` option (the old `desktop` and `laptop` outputs no longer exist).
Differences between machines come from the detected inventory and the
installation checks below.

The [system module](hosts/default.nix) checks known root, EFI and home
UUIDs. Every machine uses KWallet. The original workstation retains its
kernel policy. The Victus installation retains the read-only Windows mount,
Bluetooth synchronization and casting rules. These choices follow the
installation even if a GPU changes. Review secrets and credentials before
adding a machine.

## Updating this machine

Interactive Bash terminals show Fastfetch followed by **“Recuerda los comandos de actualización programados:”**. The reminder runs no updates.
Home Manager generates `~/.bashrc` from [hosts/home.nix](hosts/home.nix).
Edit `programs.bash.initExtra` to change the reminder. These commands work
from any directory.

| Command | What it does |
| --- | --- |
| `~/nixos-config/actualizar --detectar` | Show the local inventory without building or activating NixOS. |
| `~/nixos-config/actualizar --gpg` | Export the public half of every local GPG secret key to `keys/<fingerprint>.asc`. It does not build, update or commit. |
| `~/nixos-config/actualizar --gpg-nuke` | **Irreversible.** Revoke every GPG secret key on this machine and re-export the public keys. Requires typing `REVOCAR`. |
| `~/nixos-config/actualizar --gpg-hard-nuke` | **Irreversible.** As above, plus apply `keys/revocations/<fingerprint>.rev` certificates to the keys of other machines. Requires typing `REVOCAR TODO`. |
| `~/nixos-config/actualizar` | Update the main flake lock and build NixOS without building dev shells. |
| `~/nixos-config/actualizar --todo` | Refresh all flake inputs and the releases managed by the script, then build the local system. See [agent pins](#desktop-cloud-agents). |
| `~/nixos-config/actualizar --devshell` | List shells and select by number or name in a terminal. Press Enter to cancel. |
| `~/nixos-config/actualizar --devshell developer gnuradio` | Evaluate and build only the named shells. |
| `~/nixos-config/actualizar --devshells --todo` | Build all hardware-compatible shells. Use `--omitir-shell NAME...` to skip some. |
| `~/nixos-config/actualizar --comprobar` | Validate the current checkout without updating dependencies. |
| `~/nixos-config/actualizar --comprobar --aplicar` | Rebuild the reviewed checkout and activate it with sudo. |
| `~/nixos-config/actualizar --restaurar ID` | Restore a backup by its printed ID and validate it. |

### Review before activation

Run `./actualizar` to update the shared flake inputs and build NixOS.
Use `--todo` to also refresh releases managed by the script. It refreshes Codex, both Ollama builds, Orca, SONE,
codebase-memory-mcp and HyprEmoji, then runs `nix flake update --refresh`
in this repository only. Independent project flakes keep their own lockfiles.

**Full update and review**

```sh
~/nixos-config/actualizar --todo
git -C ~/nixos-config diff
```

Dev shell commands use the current shared `flake.lock` and never activate
or build NixOS. Run them after updating the main flake to pick up changes.
`--devshells --todo` selects general shells and compatible GPU toolchains.
The updater tries each selected shell and returns a nonzero status if any
fail. It prints the log paths for failed shells. Without a terminal,
`--devshell` prints one name per line and exits.

The updater retries the optional desktop apps in `optionalApps` in
`modules/core/packages.nix` on every build, including `--comprobar`.
If an app fails, even due to a download error, the candidate generation
omits it. Review the summary before activation. Direct flake builds
include all apps by default. `--todo` follows the configured channels
and releases without falling back to older versions.

After reviewing the diff, run
`~/nixos-config/actualizar --comprobar --aplicar` to activate
the system. This step reuses the selected versions and skips the full
devShell build. Follow any reboot instructions printed by the script.

The [script](actualizar) builds NixOS, checks the Lua configuration with
the candidate Hyprland binary and prints the package differences against
the running system. Review those and `git -C ~/nixos-config diff` before
running the activation command. Activation builds from the files on disk,
so review any edits made between the two steps. A build cannot test login
on physical monitors.

Add `--perfiles` to the activation command only if you also want to upgrade
the user profile. Orca updates with the AI shell. Run
`~/nixos-config/actualizar --help` for all options.

### Recovering an update

Backups made before the hosts were unified (when `actualizar` took `--host`)
need the matching Git revision.
Before updating or restoring, the script backs up `flake.nix`, `flake.lock`,
`modules/core/ollama-bin.nix`, `modules/desktop/hypremoji/package.nix` and
its adjacent `Cargo.lock`. Restoring a backup created before Ollama was
included leaves the current Ollama package definition in place.
Find the backup ID in the command output or list saved directories with
`ls "${XDG_STATE_HOME:-$HOME/.local/state}/nixos-config/actualizar"`.

Required update and system validation failures restore those files automatically. A manual
restore first saves a fresh backup, then overwrites later edits to the
files in the selected backup. Activation remains a separate step. For a failure **after activation**, use the
[system rollback instructions](#rebuilding-this-machine). Nix profiles have
their own generation histories.

## Rebuilding this machine

```sh
git clone --recurse-submodules https://github.com/nomadstar/nixos-config.git
cd nixos-config
./actualizar --comprobar
./actualizar --comprobar --aplicar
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

### Reclaiming Nix store space

`df -h /nix` reports the entire filesystem containing the store. Use
`du -sh /nix/store` for the store itself. To investigate a large package,
pass its full store path to `nix-store --query --roots`. A development
shell, a project runtime or a temporary build link can keep it alive.

```sh
nix-store --gc --print-dead  # Preview unreferenced paths
nix-store --gc               # Collect them, keeping profile generations
nix-store --optimise         # Share identical files through hard links
```

Remove a temporary build link only after checking its target and confirming
the build is obsolete. Keep the booted system and project runtimes intact.
Two builds of PyTorch for different Python versions can both be in use.
Ollama model downloads are stored separately and survive Nix garbage collection.

## Installing on new hardware from a NixOS Live ISO

This configuration targets **x86_64 Linux with UEFI**, a plain ext4 root,
a FAT EFI partition mounted at `/boot`, and optional separate ext4 `/home`.
For encrypted storage, RAID, other architectures or custom swap, adapt the
storage and boot modules before installation. Inspect all mounts first.

```sh
# On the target machine, after mounting the target filesystems under /mnt
cd /mnt/etc/nixos-config
findmnt -R /mnt
inventory=$(nix run .#detect-hardware -- --root /mnt) || exit 1
system=$(NANIXOS_HARDWARE="$inventory" nix build --impure --no-link --print-out-paths \
  .#nixosConfigurations.nanixos.config.system.build.toplevel) || exit 1
# Review the selected hardware and storage before installation
nixos-install --root /mnt --system "$system"
```

## Optional devShells

Run these examples from `~/nixos-config`. The AI shell includes Codex,
GitHub Copilot CLI (`copilot`), OpenCode, Claude Code, Antigravity CLI
(`agy`), Orca and the Hermes launchers. The active system supplies Ollama.

```sh
nix develop .#ai         # Orca and AI agents on either machine
nix develop .#cuda       # CUDA toolkit and nvcc
nix develop .#hip        # AMD HIP compiler and ROCm diagnostics
nix develop .#rapids     # NVIDIA data science environment
nix develop .#developer  # .NET SDK + VS Code + Antigravity IDE - GUI editors, kept out of
                          # both the base system and the ai shell since they're
                          # heavy and only needed on demand
nix develop .#pentest    # nmap, wireshark, gobuster, hydra, sqlmap, netcat
nix develop .#gnuradio   # GNU Radio Companion without the rest of the SDR suite
nix develop .#sdr        # rtl-sdr, gqrx, gnuradio
```

Leaving a shell restores the previous environment. User data such as Hermes
settings and models downloaded by the Ollama service persists across sessions.

### Local shell package manager

Run `./tienda` for interactive mode or use individual commands.

```sh
./tienda listar
./tienda buscar hello
./tienda agregar default hello
nix develop .#default -c hello
./tienda quitar default hello
```

Search lists top-level nixpkgs attribute names. Dotted package paths also
work when adding extras. Nix builds the selected shell before saving
`shell-packages.json`. Removing an extra leaves the original shell definition
intact. A broken base shell can prevent validation. `./tienda actualizar`
runs `./actualizar --todo` for the whole repository, including shared inputs.
Run `./actualizar --devshells --todo` separately to verify shells.

### GNU Radio and Clang 23

Use `nix develop .#gnuradio -c gnuradio-companion` to launch Companion
independently of the other SDR tools. Both radio shells use the same overlay.

At nixpkgs revision `cdaea047`, CastXML 0.7.0 calls a Clang API that
was renamed in Clang 23. This blocks the build of pygccxml and GNU Radio.
The overlay applies the lookup change from
[CastXML 315fbacc](https://github.com/CastXML/CastXML/commit/315fbacc4e4b9c7ea21d25ad489a90b73a526326)
when the old call is present and Clang is at least 23. Remove the overlay
once nixpkgs includes the fix and both shells build without it.

### Tool placement

Keep development tools in the shells that use them. Before adding a
package to `environment.systemPackages`, check the shell inputs and
whether an enabled NixOS module already provides it.

| Tool | Where to run it |
| --- | --- |
| Orca and `orca-ide` | `#ai` |
| JDK 21 | `#ai`, `#developer` |
| ripgrep (`rg`) | `#ai`, `#developer`, `#pentest` |
| `socat` and `tcpdump` | `#pentest` |
| FFmpeg CLI | `#sdr` |

Git and Neovim come from NixOS program modules. Libraries in
`programs.nix-ld.libraries` support external binaries. The Ollama system
service keeps its own GPU backend so it can serve requests outside a shell.

### Desktop cloud agents

The AI shell adds three CLIs through `agentTools` in [flake.nix](flake.nix).
They stay out of the base system. Each provider manages
its own login, model selection and usage limits.

| Agent | Command | Package source |
| --- | --- | --- |
| Cursor | `cursor-agent` | `nixpkgs` → `cursor-cli` |
| Kiro | `kiro-cli` | `nixpkgs` → `kiro-cli` |
| Kilo Code | `kilo` | `@kilocode/cli-linux-x64` 7.10.0 |

Check all three from the repository root without opening an interactive shell.

```sh
nix develop .#ai --command bash -ec '
  for agent in cursor-agent kiro-cli kilo; do
    "$agent" --version
  done'
```

**Kiro sign-in on the desktop.** If Firefox does not open from an Orca
terminal, run the following inside `#ai` for a free AWS Builder ID account.

```sh
kiro-cli login --license free --use-device-flow
```

Open the URL printed by Kiro in Firefox, enter the one-time code there and
keep the terminal open until sign-in finishes. Keep the code private.

Cursor and Kiro follow the locked `nixpkgs` revision. The `agentBinary`
helper fetches Kilo's official Linux x64 binary and patches it for NixOS.
To upgrade Kilo, substitute the desired version in
`npm view @kilocode/cli-linux-x64@7.10.0 dist.integrity`. Update the version
and SHA-512 integrity string together in `agentTools`, then rerun the
version check. `actualizar --todo` leaves this pin
unchanged.

### Codex and Hermes

`--todo` pins the official Codex Linux package and its SHA-256 hash in
[flake.nix](flake.nix). The build checks that `codex --version` matches
the pinned release. To check it without entering the AI shell, run
`nix run ~/nixos-config#codex -- --version`.

Hermes manages its own installation and updates. On each machine, the
launcher looks for `~/.hermes/hermes-agent/.hermes/bin/hermes`, then
`~/.hermes/hermes-agent/.venv/bin/hermes`, then `~/.local/bin/hermes`.
If none exists, follow the [Hermes installation guide](https://hermes-agent.nousresearch.com/docs/getting-started/quickstart).
Run `hermes --version` and `hermes doctor` in the AI shell.

Use `hermes` for the user's configured provider. Use `hermes-ollama` to
start a chat through `http://127.0.0.1:11434/v1` for that session. The
launcher passes through extra chat arguments and keeps the usual tools.
The local launcher defaults to `gemma4:12b` on every machine.
Check available GPU memory before pulling the model, especially on
portable machines with a small discrete GPU.

```sh
systemctl is-active ollama
ollama list
ollama pull gemma4:12b  # Only needed if missing
hermes-ollama
```

With Hermes installed and Ollama running, launch directly from any directory
without loading the development toolchain.

```sh
nix run ~/nixos-config#hermes-ollama
```

To use another installed model, set `HERMES_OLLAMA_MODEL` to the exact
name from `ollama list` for that invocation. For example, the smaller
model used in the [RTX 2050 test](#gpu-compatibility) can be selected with
`HERMES_OLLAMA_MODEL=qwen3.5:0.8b hermes-ollama` if installed.

#### Automatic local fallback

On the Radeon workstation, regular `hermes` sessions use the configured cloud provider
first. To reproduce the local fallback, merge the following keys into
`~/.hermes/config.yaml`. Keep the existing top-level `model` block and
any other providers. If `fallback_providers` already exists, append the
entry in the desired order. This file belongs to the user and stays outside
the flake.

```yaml
providers:
  ollama-launch:
    name: Ollama
    base_url: http://127.0.0.1:11434/v1
    api_key: ollama  # Local placeholder
    default_model: gemma4:12b
    context_length: 65536
    models:
      - "gemma4:12b"
fallback_providers:
  - provider: ollama-launch
    model: gemma4:12b
    base_url: http://127.0.0.1:11434/v1
    api_mode: chat_completions
```

Check the local route with `hermes-ollama -Q -q 'Reply only LOCAL_OK'`.
For a persistent gateway, run `hermes gateway status` and restart it with
`hermes gateway restart` when idle if it needs to reload the configuration.
Hermes can switch to Ollama after a quota error. Other agents launched by
Orca handle their own limits independently.

### Orca

The `#ai` shell provides [Orca](https://www.onorca.dev/) and
its companion CLI `orca-ide` from the same [Linux AppImage](https://github.com/stablyai/orca/releases).
Start it from any directory with the command below. This gives new agent
terminals the shell's `PATH`. Keep both Nix profiles and `~/.local/bin`
free of separate Orca launchers.

```sh
nix develop ~/nixos-config#ai --command orca
```

If Orca still uses an older CLI after an update, fully quit the app and
relaunch it from the new shell. Check `command -v` in an Orca terminal
and use executable names in agent settings where possible. Absolute
`/nix/store/…` overrides can become stale after garbage collection.

**Checking unexpected project files.** In the affected worktree, run
`git ls-files -- .gitignore .mcp.json` to identify tracked files and
`git status --short --ignored -- .gitignore .mcp.json` to check local changes.
This repository tracks both files. On 2026-12-18, importing an empty
repository and creating an empty Orca worktree on the Victus laptop produced
neither file. The reported automatic generation remains unresolved.
No automation was disabled.

### GPU compatibility

| Detected mode | AI shell | Example GPU | Ollama package |
| --- | --- | --- | --- |
| `prime` / `nvidia` | `ai` | GeForce RTX 2050 (Victus laptop) | `ollama-cuda-bin` |
| `radeon` / `apu-amd` | `ai` | Radeon RX 9060 XT (workstation) | `ollama-rocm-bin` |

The [NixOS service](modules/core/ollama.nix) selects the backend from the
detected hardware profile (`./actualizar --detectar`), checks for GPU devices and rejects CPU-only startup.
It requests a context length of 65,536 tokens. The [package definition](modules/core/ollama-bin.nix)
uses precompiled Linux binaries from Ollama and adapts their libraries for
NixOS. The ROCm build also includes the upstream ROCm archive. The CUDA
development toolkit in `cuda` has separate build dependencies.

While a model is loaded, check the processor column, context and backend.

```sh
ollama ps
journalctl -u ollama -b --no-pager | grep -Ei 'inference compute|offloaded|flash.att|KV buffer'
```

**Laptop test on 2026-12-18.** Codex 0.179.0 ran in the former laptop-only shell. Hermes
1.0.7 reached Ollama 0.40.22 with `qwen3.5:0.8b`. Ollama reported 26/26
layers on CUDA, 100% GPU placement and a 65,536-token context. Flash
Attention activated automatically. The FP16 KV cache used 128 MiB.
TurboQuant was not enabled. These measurements apply to that model and
release.

**Workstation test on 2026-12-20.** Ollama 0.40.25 ran `gemma4:12b` (Q4_K_M)
on the Radeon RX 9060 XT with 100% GPU placement and a 65,536-token
context. The local Hermes chat returned `LOCAL_OK`. In a separate test
profile, a simulated HTTP 429 quota error triggered the switch to
`ollama-launch` and Gemma returned `BACKUP_OK`.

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
- **Shell prompt**: `programs.oh-my-posh` in `hosts/home.nix`, themed from
  `hosts/oh-my-posh-matrix.json`.
- **Cursor**: `modules/desktop/matrix-cursors.nix` recolors
  `capitaine-cursors`' source SVGs (white -> `#00ff41`, blue accent -> same)
  before its normal inkscape+xcursorgen build, rather than hand-drawing a
  cursor theme from scratch.
- **GTK/libadwaita apps** (regreet, nemo, ...): `dconf.settings` in
  `hosts/home.nix` sets `color-scheme = "prefer-dark"` and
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

### KWallet and GPG

The [wallet module](hosts/kwallet.nix) is imported on every machine. It uses KDE's
`ksecretd` for Secret Service and KWallet Manager for the graphical interface.
KeePassXC is no longer installed or started. Choose GPG when creating a wallet.
Pinentry asks for the private key passphrase when needed. Browser extensions
that talked directly to KeePassXC no longer apply.

A new machine needs the private GPG key before the wallet can open. Import it
from the offline USB backup with `gpg --import`, then compare the fingerprint
with [keys/kwallet-public.asc](keys/kwallet-public.asc). The age recovery key
for sops is stored in KWallet with a second copy on the USB drive.

#### Migrating from KeePassXC

The old database stays as a backup. Export it, import it into KWallet, verify
the entries and wipe the export.

```sh
nix shell nixpkgs#keepassxc -c keepassxc-cli export ~/Contraseñas.kdbx > /tmp/kp.xml
# Import in KWallet Manager or with secret-tool, check the entries, then:
shred -u /tmp/kp.xml
```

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

Every machine uses [the shared Home Manager module](hosts/writable-config.nix)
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
[`hyprland.lua`](home/hypr/hyprland.lua) on every machine. It reads the layout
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
side. Fully reverted (`hyprland.conf`, and the per-machine `nix-plugins.conf`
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
filesystem UUIDs in `hosts/default.nix` (identify these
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
      `modules/desktop`, `hosts/default.nix`)
- [x] Home Manager managing Hyprland/Alacritty/nwg-displays/waybar/wofi from
      `home/`, and a personal Neovim config from `nvim/`
- [x] sops-nix encrypted secrets pipeline (scaffolded, one demo value)
- [x] `ai` / `developer` / `pentest` / `sdr` devShells
- [x] `monitors.conf` read by `hyprland.lua` (nwg-displays layout
      actually applies)
- [x] Shared hardware detection and a single AI shell for both machines
- [x] Nerd Fonts (`modules/core/fonts.nix`: JetBrainsMono + symbols-only),
      shared by every machine
- [x] `nemo` (`modules/core/packages.nix`, with `services.gvfs.enable` for
      trash/mounts) - the `SUPER+W` keybinding now resolves to a real binary
- [x] HyprEmoji (`modules/desktop/hypremoji.nix`, built from source - not in
      nixpkgs) - `SUPER+.` opens it, keybind/window rules sourced from the
      `home/` dotfiles the same way `monitors.conf` is
- [x] `claude` (Claude Code CLI), `opencode`, and `agy` (Antigravity CLI)
      added to the `ai` devShell; VS Code + Antigravity IDE in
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
- [ ] The `host_laptop` age key is in `.sops.yaml`, but `secrets/secrets.yaml`
      itself still needs `sops updatekeys` run from a machine that can
      already decrypt it (the workstation) before the Victus laptop can
      actually read `example_secret`
- [x] Unify `desktop`/`laptop` into one `nanixos` configuration; `actualizar`
      no longer takes `--host`
- [x] Verify Hermes and Ollama inference on the Victus laptop with CUDA
- [x] Verify Hermes and Ollama on the workstation with ROCm using the
      [GPU checks](#gpu-compatibility)
- [ ] Verify PRIME offload for the Victus laptop graphics and OpenCL on the workstation
- [ ] `modules/security` (network security, reverse engineering) as an
      opt-in NixOS module, distinct from the ad-hoc `pentest`/`sdr` devShells
      above
- [ ] Recovery/installer ISO generation
