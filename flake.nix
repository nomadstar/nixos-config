{
  description = "nanixtus reproducible NixOS configuration";

  # ============================================================================
  # 1. INPUTS
  # ============================================================================
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

    # User environment manager
    home-manager.url = "github:nix-community/home-manager/master";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    # Secret management with age / sops
    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";

    # Personal Neovim (NvChad-based) config, linked as submodule in nvim/
    # Fetched as its own input so Nix evaluation doesn't depend on the parent
    # repo's git index carrying submodule content.
    nvimConfig = {
      url = "github:nomadstar/starter";
      flake = false;
    };

    # Claude Code CLI, for the ai devShell. Not in nixpkgs.
    claude-code.url = "github:ryoppippi/nix-claude-code";

    # Google Antigravity IDE + `agy` CLI, for the ai/developer devShells.
    # Pinned with allowUnfree already configured in its own flake.
    antigravity-nix.url = "github:jacopone/antigravity-nix";

    # Reproducible ComfyUI runtime. Keep its nixpkgs pin independent: the
    # upstream flake packages ComfyUI together with matching PyTorch/ROCm
    # wheels, which can move faster than this system nixpkgs.
    comfyui-nix.url = "github:utensils/comfyui-nix";

    # Windscribe VPN client for NixOS (unofficial repack of upstream Debian build).
    # Follows nixpkgs so the package is evaluated against the same base set.
    windscribe = {
      url = "github:ParkerrDev/nixpkgs-windscribe";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # AirDrop radio backend for non-Broadcom Wi-Fi using OWL
    omdrop-owl = {
      url = "github:nomadstar/omdrop-owl";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  # ============================================================================
  # 2. OUTPUTS
  # ============================================================================
  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-unstable,
      home-manager,
      nvimConfig,
      sops-nix,
      claude-code,
      antigravity-nix,
      comfyui-nix,
      windscribe,
      omdrop-owl,
      ...
    }:
    let
      system = "x86_64-linux";

      # Base nixpkgs set (rolling, unfree-free by default)
      pkgs = nixpkgs.legacyPackages.${system};
      # Follow nixpkgs when its default catches up with the latest stable series.
      userPython = if pkgs.lib.versionAtLeast pkgs.python3.version "3.15"
        then pkgs.python3 else pkgs.python315;
      # CastXML 315fbacc4e4b, only until nixpkgs ships the Clang API change.
      radioPkgs = pkgs.extend (_: prev: {
        castxml = if prev.lib.versionOlder prev.llvmPackages.libclang.version "23" then prev.castxml else prev.castxml.overrideAttrs (old: {
          postPatch = (old.postPatch or "") + ''
            if grep -q 'getRawCommentForDeclNoCache(d)' src/Output.cxx; then
              substituteInPlace src/Output.cxx --replace-fail \
                'getRawCommentForDeclNoCache(d)' 'getRawCommentNoCache(d)'
            fi
          '';
        });
      });

      # Opt-in unfree package set (for CUDA, VSCode, etc.)
      pkgsUnfree = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };

      # Deliberately bleeding-edge package set for fast-moving tools
      pkgsUnstable = nixpkgs-unstable.legacyPackages.${system};

      copilotPkg = (import nixpkgs-unstable {
        inherit system;
        config.allowUnfreePredicate = pkg: pkgs.lib.getName pkg == "github-copilot-cli";
      }).github-copilot-cli;

      # ------------------------------------------------------------------------
      # Custom Packages & Derivations
      # ------------------------------------------------------------------------

      # Keep the upstream CLI and its companion executables together.
      codexPkg = pkgs.stdenvNoCC.mkDerivation rec {
        pname = "codex";
        version = "0.180.0";
        src = pkgs.fetchurl {
          url = "https://github.com/openai/codex/releases/download/rust-v${version}/codex-package-x86_64-unknown-linux-musl.tar.gz";
          sha256 = "2cb8bcc392ab7d5a18e767bbd7350fbd88d499ada25d6ba7baaf33dc10b70cb2";
        };
        dontUnpack = true;
        dontFixup = true;
        installPhase = ''
          mkdir -p "$out"
          tar -xzf "$src" -C "$out"
          "$out/bin/codex" --version | grep -Fx "codex-cli ${version}"
        '';
        meta.mainProgram = "codex";
      };

      # Orca: agent development environment desktop app (Linux AppImage).
      # Supply the desktop libraries expected by the upstream AppImage.
      orcaPkg = pkgs.appimageTools.wrapType2 rec {
        pname = "orca";
        version = "1.4.323";
        src = pkgs.fetchurl {
          url = "https://github.com/stablyai/orca/releases/download/v${version}/orca-linux.AppImage";
          hash = "sha256-KtA/sBN5IM0cGC16NwNYCee4sSwT/0K11nLy850/lWM=";
        };
        extraInstallCommands = ''
          ln -s ${pkgs.appimageTools.extract { inherit pname version src; }}/resources/bin/orca-ide "$out/bin/orca-ide"
        '';
        meta = {
          description = "Orca agent development environment (runs AI coding agents side by side)";
          homepage = "https://www.onorca.dev/";
          mainProgram = "orca";
          platforms = [ "x86_64-linux" ];
        };
      };

      codebaseMemoryMcp = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
        pname = "codebase-memory-mcp";
        version = "0.13.0";
        src = pkgs.fetchurl {
          url = "https://github.com/DeusData/codebase-memory-mcp/releases/download/v${finalAttrs.version}/codebase-memory-mcp-linux-amd64-portable.tar.gz";
          sha256 = "1d5faa15a19db9237fc5ccba5820f9c8c097b9e5001e28e99df7af98614c7681";
        };
        sourceRoot = ".";
        installPhase = "install -Dm755 codebase-memory-mcp $out/bin/codebase-memory-mcp";
        meta.mainProgram = "codebase-memory-mcp";
        meta.platforms = [ "x86_64-linux" ];
      });

      sonePkg = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
        pname = "sone";
        version = "0.25.1";
        src = pkgs.fetchurl {
          url = "https://github.com/lullabyX/sone/releases/download/v${finalAttrs.version}/SONE_${finalAttrs.version}_amd64.deb";
          sha256 = "01ba9ebacad43143da04ac664278d386bbcaa9fce37211ed70dedc5fb7d71d7b";
        };
        nativeBuildInputs = with pkgs; [ dpkg autoPatchelfHook wrapGAppsHook3 ];
        buildInputs = with pkgs; [
          openssl alsa-lib gtk3 gdk-pixbuf cairo glib dbus webkitgtk_4_1 libsoup_3
          gst_all_1.gstreamer gst_all_1.gst-plugins-base gst_all_1.gst-plugins-good
          stdenv.cc.cc.lib
        ];
        dontUnpack = true;
        installPhase = ''
          dpkg-deb -x "$src" unpacked
          mv unpacked/usr "$out"
        '';
        meta.mainProgram = "sone";
        meta.platforms = [ "x86_64-linux" ];
      });

      # cvbrowser: Shared browser-automation endpoint for AI coding agents
      # (Claude Code, Antigravity/agy, Codex) driving Playwright Firefox via MCP HTTP.
      cvbrowser = pkgs.writeShellApplication {
        name = "cvbrowser";
        runtimeInputs = [
          pkgs.playwright-mcp
          pkgs.procps
          pkgs.curl
        ];
        text = ''
          RUNTIME_DIR="''${XDG_RUNTIME_DIR:-/tmp}/cvbrowser"
          DATA_DIR="''${XDG_DATA_HOME:-$HOME/.local/share}/cvbrowser"
          PROFILE_DIR="''${CVBROWSER_PROFILE_DIR:-$DATA_DIR/firefox-profile-playwright}"
          PIDFILE="$RUNTIME_DIR/mcp.pid"
          LOGFILE="$RUNTIME_DIR/mcp.log"
          HOST=127.0.0.1
          PORT=8931

          mkdir -p "$RUNTIME_DIR" "$DATA_DIR" "$PROFILE_DIR"
          chmod 700 "$RUNTIME_DIR" "$DATA_DIR" "$PROFILE_DIR"
          export PLAYWRIGHT_BROWSERS_PATH=${pkgs.playwright-driver.browsers}
          # nixpkgs' mcp-server-playwright wrapper does
          # `export PLAYWRIGHT_MCP_BROWSER=''${PLAYWRIGHT_MCP_BROWSER-'chromium'}`
          # unconditionally, and the underlying server reads that env
          # var to pick the browser - setting it here selects Firefox.
          export PLAYWRIGHT_MCP_BROWSER=firefox

          is_running() {
            [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null
          }

          challenge_protocol() {
            echo "CHALLENGE PROTOCOL: if a Cloudflare Turnstile / CAPTCHA / \"verify you are human\" wall appears (an iframe from challenges.cloudflare.com is the usual tell - seen on Indeed and Fiverr, not LinkedIn) - STOP."
            echo "Do not retry the action and do not try to click/solve it yourself. Tell the user and wait: this browser is headed, so they solve it directly in the visible window; resume only once they confirm it's done."
          }

          cmd="status"
          if [ "$#" -gt 0 ]; then
            cmd="$1"
            shift
          fi

          case "$cmd" in
            start)
              if is_running; then
                echo "already running (pid $(cat "$PIDFILE")): http://$HOST:$PORT/mcp"
                exit 0
              fi
              if curl --silent --output /dev/null --connect-timeout 0.2 "http://$HOST:$PORT/mcp"; then
                echo "cannot start: $HOST:$PORT is already served by another process" >&2
                echo "stop that process before running cvbrowser start" >&2
                exit 1
              fi
              extra_args=()
              if [ "''${CVBROWSER_HEADLESS:-0}" = "1" ]; then
                extra_args+=(--headless)
              fi
              if [ "''${CVBROWSER_ISOLATED:-0}" = "1" ]; then
                extra_args+=(--isolated)
                profile_description="ephemeral in-memory profile"
              else
                extra_args+=(--user-data-dir "$PROFILE_DIR")
                profile_description="dedicated profile: $PROFILE_DIR"
              fi
              extra_args+=("$@")
              nohup mcp-server-playwright --browser firefox --host "$HOST" --port "$PORT" "''${extra_args[@]}" \
                < /dev/null \
                > "$LOGFILE" 2>&1 &
              echo $! > "$PIDFILE"
              ready=0
              for _ in $(seq 1 50); do
                if ! is_running; then
                  break
                fi
                if curl --silent --output /dev/null "http://$HOST:$PORT/mcp" && is_running; then
                  ready=1
                  break
                fi
                sleep 0.1
              done
              if [ "$ready" = "1" ]; then
                echo "started (pid $(cat "$PIDFILE")): http://$HOST:$PORT/mcp  (legacy SSE: http://$HOST:$PORT/sse)"
                echo "$profile_description"
                challenge_protocol
              else
                echo "failed to start - see $LOGFILE" >&2
                rm -f "$PIDFILE"
                exit 1
              fi
              ;;
            stop)
              if is_running; then
                kill -TERM "$(cat "$PIDFILE")"
                echo "sent SIGTERM to $(cat "$PIDFILE")"
              else
                echo "not running"
              fi
              rm -f "$PIDFILE"
              ;;
            kill)
              if is_running; then
                pid="$(cat "$PIDFILE")"
                pkill -KILL -P "$pid" 2>/dev/null || true
                kill -KILL "$pid" 2>/dev/null || true
                echo "killed $pid and its children"
              else
                echo "not running"
              fi
              rm -f "$PIDFILE"
              ;;
            status)
              if is_running; then
                echo "running (pid $(cat "$PIDFILE")): http://$HOST:$PORT/mcp"
              else
                echo "not running"
              fi
              ;;
            logs)
              tail -n 50 -f "$LOGFILE"
              ;;
            login)
              if is_running; then
                echo "stop cvbrowser before opening its profile for manual login" >&2
                exit 1
              fi
              firefox_bins=("$PLAYWRIGHT_BROWSERS_PATH"/firefox-*/firefox/firefox)
              if [ "''${#firefox_bins[@]}" -ne 1 ] || [ ! -x "''${firefox_bins[0]}" ]; then
                echo "cannot locate the Playwright-pinned Firefox executable" >&2
                exit 1
              fi
              echo "opening dedicated profile for manual login: $PROFILE_DIR"
              echo "close Firefox completely before running cvbrowser start"
              exec "''${firefox_bins[0]}" --no-remote --profile "$PROFILE_DIR"
              ;;
            profile)
              echo "$PROFILE_DIR"
              ;;
            protocol)
              challenge_protocol
              ;;
            *)
              echo "usage: cvbrowser {start|stop|kill|status|logs|login|profile|protocol}" >&2
              exit 1
              ;;
          esac
        '';
      };

      # ------------------------------------------------------------------------
      # Development Shell Builders
      # ------------------------------------------------------------------------

      # Hermes manages its own Python runtime and updates in ~/.hermes.
      # Expose the official user installation in every AI shell.
      hermesPkg = pkgs.writeShellScriptBin "hermes" ''
        root="$HOME/.hermes/hermes-agent"
        for bin in "$root/.hermes/bin/hermes" "$root/.venv/bin/hermes" "$HOME/.local/bin/hermes"; do
          if [[ -x "$bin" && ! "$bin" -ef "$0" ]]; then
            exec "$bin" "$@"
          fi
        done
        echo "No se encontró Hermes. https://hermes-agent.nousresearch.com/docs/getting-started/quickstart" >&2
        exit 1
      '';
      # Explicit local chat leaves normal Hermes provider and tools untouched.
      hermesOllama = pkgs.writeShellScriptBin "hermes-ollama" ''
        exec ${hermesPkg}/bin/hermes chat --provider custom --base-url http://127.0.0.1:11434/v1 \
          --model "''${HERMES_OLLAMA_MODEL:-gemma4:12b}" "$@"
      '';

      # Official Linux binaries, pinned to the npm release integrity hashes.
      agentBinary = pname: scope: version: hash:
        pkgs.stdenv.mkDerivation {
          inherit pname version;
          src = pkgs.fetchurl {
            url = "https://registry.npmjs.org/@${scope}/cli-linux-x64/-/cli-linux-x64-${version}.tgz";
            inherit hash;
          };
          nativeBuildInputs = [ pkgs.autoPatchelfHook ];
          buildInputs = [ pkgs.stdenv.cc.cc.lib pkgs.zlib ];
          dontStrip = true;
          installPhase = ''
            find . -type f
            install -Dm755 "$(find . -type f -name '${pname}' -print -quit)" "$out/bin/${pname}"
          '';
        };

      tools = import ./modules/hardware/tools.nix { inherit pkgs; };
      inventory = builtins.getEnv "NANIXOS_HARDWARE";
      mkSystem = machine: nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = {
          inherit pkgsUnstable codebaseMemoryMcp machine userPython;
          sone = sonePkg;
        };
        modules = [
          ./hosts
          sops-nix.nixosModules.sops
          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.backupFileExtension = "hm-backup";
            home-manager.extraSpecialArgs = {
              inherit nvimConfig;
              windowsIntegration = machine.mounts."/" == "250d006f-e9c4-4e78-beaa-e14230329b51";
            };
            home-manager.users.nanixtus = import ./hosts/home.nix;
          }
          windscribe.nixosModules.windscribe
          { services.windscribe.enable = true; }
          omdrop-owl.nixosModules.default
          { services.omdrop-owl.enable = true; }
        ] ++ pkgs.lib.optionals machine.gfx1200 [
          ((import ./modules/services/comfyui-profile.nix).outputs {
            self = { };
            inherit comfyui-nix;
          }).nixosModules.default
          { services.comfyui.enable = true; }
        ];
      };
    in
    {
      # ========================================================================
      # 3. STANDALONE PACKAGES
      # ========================================================================
      packages.${system} = {
        python = userPython;
        detect-hardware = tools.detectHardware;
        codex = codexPkg;
        hermes-ollama = hermesOllama;
        sone = sonePkg;
        default = sonePkg;
      };

      # ========================================================================
      # 4. NIXOS SYSTEM CONFIGURATIONS
      # ========================================================================
      # Pure callers can supply a recorded inventory. Only the updater reads
      # live hardware, passing its snapshot explicitly across the Nix boundary.
      lib.mkSystem = mkSystem;
      nixosConfigurations = pkgs.lib.optionalAttrs (inventory != "") {
        nanixos = mkSystem (builtins.fromJSON inventory);
      };

      # Optional, on-demand tool sets: `nix develop .#<name>`. Nothing here
      # is installed into the system config - these are throwaway shells.
      lib.catalog = builtins.attrNames pkgs;
      devShells.${system} = self.lib.shellsWithExtras
        (builtins.fromJSON (builtins.readFile ./shell-packages.json));
      lib.shellsWithExtras = extras: builtins.mapAttrs (name: shell:
        let
          names = extras.${name} or [];
          packages = map (key: pkgs.lib.attrByPath (pkgs.lib.splitString "." key)
            (throw "Unknown nixpkgs package: ${key}") pkgs) names;
          tools = {
            ai = [];
            latexedit = [ "jinja2" "pyyaml" ];
            camoufox = [ "camoufox[geoip]" ];
            rapids = [];
          };
        in shell.overrideAttrs (old: {
          nativeBuildInputs = [ userPython pkgs.uv ] ++ (old.nativeBuildInputs or []) ++ packages;
          shellHook = (old.shellHook or "") + "\n" + ''
            # Keep the interactive interpreter separate from package-specific runtimes.
            unset PYTHONPATH PYTHONHOME VIRTUAL_ENV
            export PATH="${userPython}/bin:$PATH"
          '' + pkgs.lib.optionalString (tools ? ${name}) ''
            envDir="$HOME/.venvs/nanixos-${name}-${userPython.version}"
            if [ ! -x "$envDir/bin/python" ] || [ ! -f "$envDir/.ready" ]; then
              uv venv --allow-existing --python ${userPython}/bin/python3 "$envDir" &&
                uv pip install --python "$envDir/bin/python" pip virtualenv ${pkgs.lib.escapeShellArgs tools.${name}} &&
                touch "$envDir/.ready"
            fi
            if [ -x "$envDir/bin/python" ] && [ -f "$envDir/.ready" ]; then
              source "$envDir/bin/activate"
            else
              echo "No se pudo preparar $envDir. Se usa el Python de Nix." >&2
            fi
          '' + pkgs.lib.optionalString (name == "rapids") ''
            if ! python3 -c 'import cudf, cuml' 2>/dev/null; then
              echo "RAPIDS: cuDF y cuML no están disponibles para este entorno." >&2
            fi
          '';
        })
      ) (rec {
        default = import ./devshells/default-flake.nix { inherit browserAgent; };
        ai = import ./devshells/ai-flake.nix {
          inherit pkgs pkgsUnfree pkgsUnstable system userPython;
          inherit copilotPkg claude-code antigravity-nix codexPkg hermesPkg hermesOllama;
          inherit orcaPkg agentBinary browserAgent camoufox;
        };
        cuda = import ./devshells/cuda-flake.nix { inherit pkgs pkgsUnfree; };
        comfyui = import ./devshells/comfyui-flake.nix { inherit pkgs comfyui-nix system; };
        pentest = import ./devshells/pentest-flake.nix { inherit pkgs userPython; };
        gnuradio = import ./devshells/gnuradio-flake.nix { inherit radioPkgs; };
        sdr = import ./devshells/sdr-flake.nix { inherit radioPkgs; };
        rapids = import ./devshells/rapids-flake.nix { inherit pkgs pkgsUnfree; };
        developer = import ./devshells/developer-flake.nix { inherit pkgs pkgsUnfree antigravity-nix system; };
        hip = import ./devshells/hip-flake.nix { inherit pkgs; };
        latexedit = import ./devshells/latexedit-flake.nix { inherit pkgs; };
        camoufox = import ./devshells/camoufox-flake.nix { inherit pkgs; };
        browserAgent = import ./devshells/browserAgent-flake.nix { inherit pkgs cvbrowser; };
      });

      # ========================================================================
      # 6. CHECKS & TESTS (`nix flake check`)
      # ========================================================================
      checks.${system} = {
        hardware = pkgs.runCommand "hardware-tests" {} ''
          cp ${./modules/hardware/detect_hardware.py} detect_hardware.py
          cp ${./modules/hardware/test_detection.py} test_detection.py
          cp ${./modules/hardware/npu-models.json} npu-models.json
          ${pkgs.python3}/bin/python3 -B test_detection.py
          touch "$out"
        '';
        gpu-classify = pkgs.runCommand "gpu-classify-tests" {} ''
          ${tools.detectGpuSelftest}/bin/detect-gpu-selftest
          touch "$out"
        '';
      };
    };
}
