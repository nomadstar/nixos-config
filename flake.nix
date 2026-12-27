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

      # The active NixOS service supplies the matching Ollama CLI.
      mkAiShell = { extraShells, agentTools }:
        pkgs.mkShell {
          name = "ai-devshell";
          inputsFrom = extraShells;
          packages =
            [ copilotPkg ]
            ++ (with pkgs; [
              userPython
              dotnet-sdk
              uv
              claude-code.packages.${system}.default
              antigravity-nix.packages.${system}.google-antigravity-cli
              jdk21
              ripgrep
              nodejs
              yarn
              bun
              pnpm
              poppler-utils
              tesseract
              pandoc
            ])
            ++ [
              pkgsUnstable.opencode
              codexPkg
              hermesPkg
              hermesOllama
            ]
            ++ agentTools;

          shellHook = ''
            export LD_LIBRARY_PATH="${pkgs.libgbm}/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
            # Avoid importing Python modules from the other shells in inputsFrom.
            unset PYTHONPATH PYTHONHOME
            aiEnv="$HOME/.venvs/nanixos-ai-${userPython.version}"
            if [ ! -x "$aiEnv/bin/virtualenv" ]; then
              uv venv --allow-existing --python ${userPython}/bin/python3 "$aiEnv" &&
                uv pip install --python "$aiEnv/bin/python" pip virtualenv
            fi
            if [ -x "$aiEnv/bin/virtualenv" ]; then
              source "$aiEnv/bin/activate"
            fi
            export CAMOUFOX_TOOL_DIR="''${XDG_DATA_HOME:-$HOME/.local/share}/uv/tools/camoufox-browser-0.1.1-py${userPython.pythonVersion}"
            export CAMOUFOX_BIN_DIR="''${XDG_DATA_HOME:-$HOME/.local/share}/uv/bin/camoufox-browser-0.1.1-py${userPython.pythonVersion}"
            export PATH="$CAMOUFOX_BIN_DIR:$PATH"

            if [ ! -x "$CAMOUFOX_BIN_DIR/camoufox-mcp" ] || [ ! -x "$CAMOUFOX_BIN_DIR/camoufox-browser" ]; then
              mkdir -p "$CAMOUFOX_BIN_DIR"
              UV_TOOL_DIR="$CAMOUFOX_TOOL_DIR" \
                UV_TOOL_BIN_DIR="$CAMOUFOX_BIN_DIR" \
                uv tool install \
                  --python ${userPython}/bin/python3 \
                  'camoufox-browser[mcp]==0.1.1'
            fi
          '';
        };
    in
    {
      # ========================================================================
      # 3. STANDALONE PACKAGES
      # ========================================================================
      packages.${system} = {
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
        in if names == [] then shell else shell.overrideAttrs (old: {
          nativeBuildInputs = (old.nativeBuildInputs or []) ++ packages;
        })
      ) (rec {
        # Keep the browser/Node toolchain as the default `nix develop`
        # environment; named shells only add to it through inputsFrom.
        default = browserAgent;

        ai = mkAiShell {
          extraShells = [ browserAgent camoufox ];
          agentTools = with pkgsUnfree; [
            orcaPkg
            cursor-cli
            kiro-cli
            (agentBinary "kilo" "kilocode" "7.10.0"
              "sha512-ne9xkys3Xf/91vTFAufJ8L9FTJuTazxPrkj9KtEys2pU6arhPJgD6tyqt6vbVBUqKpJsFfX1aTVCsH+RFxKOnw==")
          ];
        };

        cuda = pkgs.mkShell {
          packages = with pkgsUnfree.cudaPackages; [ cudatoolkit cuda_nvcc ];
        };

        # ComfyUI with ROCm acceleration for the desktop's AMD Radeon GPU.
        # Runtime data (models, custom nodes, inputs, and outputs) remains
        # writable outside the Nix store under ~/.config/comfy-ui.
        comfyui = pkgs.mkShell {
          name = "comfyui-rocm-shell";
          packages = [ comfyui-nix.packages.${system}.rocm ];
          shellHook = ''
            echo "ComfyUI ROCm shell ready; run: comfy-ui --open"
          '';
        };

        pentest =
          let
            # python3Packages.scapy/scrapy on their own wouldn't be
            # importable - separate packages in `packages` just add their
            # own store paths to PATH, they don't get merged into a bare
            # `python3`'s sys.path. withPackages builds one interpreter
            # with both baked into its site-packages instead.
            pythonWithScapyScrapy = pkgs.python3.withPackages (ps: [
              ps.scapy
              ps.scrapy
            ]);

            patator = pkgs.python3Packages.buildPythonApplication {
              pname = "patator";
              version = "1.1.0";
              pyproject = true;
              src = pkgs.fetchFromGitHub {
                owner = "lanjelot";
                repo = "patator";
                tag = "1.1.0";
                hash = "sha256-HEQg0lrnV3O45As0pNDL7BoYa6BSBZaMmbMI848KHjI=";
              };
              build-system = [ pkgs.python3Packages.hatchling ];
              dependencies = with pkgs.python3Packages; [
                paramiko
                pycurl
                impacket
                mysqlclient
                psycopg2
                pycryptodomex
                dnspython
                ipy
                pysnmp
              ];
              dontCheckRuntimeDeps = true;
              doCheck = false;
            };
          in
          pkgs.mkShell {
            name = "pentest-devshell";
            packages = with pkgs; [
              # Red
              nmap masscan netcat-gnu socat tcpdump
              bettercap responder mitmproxy proxychains zap wireshark

              # Recon / DNS / OSINT
              dnsutils whois dnsrecon amass theharvester whatweb

              # Web
              gobuster ffuf feroxbuster nikto nuclei sqlmap commix

              # Credenciales
              thc-hydra hashcat hashcat-utils john cewl crunch
              medusa ncrack crowbar brutespray patator

              # Post-explotación / AD
              metasploit netexec evil-winrm enum4linux-ng smbmap

              # Utilidades
              seclists jq ripgrep git curl pipx
              pythonWithScapyScrapy
              nodejs yarn bun pnpm
            ];
            shellHook = ''
              # netexec (and possibly others here) exports its own PYTHONPATH
              # - its whole python3.12 dependency closure - into this shell's
              # environment. That leaks into any other python3 invocation,
              # including pythonWithScapyScrapy's python3.13 (mismatched
              # compiled-extension ABI, e.g. lxml failing to import etree).
              # Each tool's own wrapper script sets its PYTHONPATH again right
              # before running itself, so this is safe to drop.
              unset PYTHONPATH
              export PATH="$HOME/.local/bin:$PATH"
              # dumpcap del devshell no tiene CAP_NET_RAW/CAP_NET_ADMIN; anteponer
              # /run/wrappers/bin para que Wireshark use el dumpcap con capabilities
              # que instala programs.wireshark.enable (modules/core/security.nix).
              export PATH="/run/wrappers/bin:$PATH"
              # bettercap/responder/mitmproxy/etc. all drag their own plain
              # python3 into this shell's PATH as a runtime dependency, ahead
              # of pythonWithScapyScrapy above (packages list order doesn't
              # control PATH priority - closure order does), so a bare
              # `python3` here would silently resolve to one *without* scapy
              # or scrapy. Force it back to the front explicitly.
              export PATH="${pythonWithScapyScrapy}/bin:$PATH"
              echo "pentest-devshell listo: patator=$(command -v patator) secretsdump=$(command -v secretsdump.py)"
            '';
          };

        gnuradio = radioPkgs.mkShell {
          packages = [ radioPkgs.gnuradio ];
        };

        sdr = radioPkgs.mkShell {
          name = "sdr-devshell";
          packages = with radioPkgs; [
            # Drivers / hardware
            rtl-sdr hackrf airspy airspyhf soapysdr uhd

            # GUI
            gqrx cubicsdr sdrpp

            # Análisis / pentesting RF
            urh inspectrum multimon-ng rtl_433 dump1090-fa

            # GNU Radio / DSP
            radioPkgs.gnuradio gnuradioPackages.osmosdr python3

            # Modos digitales
            fldigi direwolf wsjtx

            # GPS / satélites (gps-sdr-sim no está en nixpkgs, se cayó del shell)
            gpsd gnss-sdr gpredict

            # Audio / utilidades
            sox ffmpeg audacity pavucontrol
            nodejs yarn bun pnpm
          ];
        };

        # RAPIDS (cuDF/cuML/...) has no real nixpkgs packaging - it ships as
        # prebuilt manylinux pip wheels. Their compiled extensions hardcode
        # a standard-distro dynamic linker path that doesn't exist on
        # NixOS - modules/core/packages.nix's nix-ld fixes that system-wide, and
        # modules/hardware/nvidia-prime.nix exports
        # LD_LIBRARY_PATH so they can also find the actual GPU driver's
        # libcuda.so.1. With both in place a plain venv + pip install just
        # works, no FHS/chroot layer needed here (an earlier buildFHSEnv
        # version of this shell hit real problems: `.env` skips the actual
        # sandbox, and the alternative - `exec`ing into the wrapper's own
        # bash - breaks `nix develop -c CMD`; not needed once nix-ld covers
        # the same problem at the system level instead).
        #
        # RAPIDS requires an NVIDIA GPU.
        #
        # First use, inside `nix develop .#rapids`:
        #   python3 -m venv ~/.venvs/rapids && source ~/.venvs/rapids/bin/activate
        #   pip install --extra-index-url=https://pypi.nvidia.com cudf-cu12 cuml-cu12 ipykernel
        #   python -m ipykernel install --user --name rapids --display-name "RAPIDS (CUDA 12.8)"
        #   jupyter lab   # then pick the "RAPIDS" kernel in the notebook
        # cu12 matches this nixpkgs' cudaPackages.cudatoolkit (12.8) - if a
        # future `nix flake update` bumps that to a cu13 release, the pip
        # install line needs to follow. ~/.venvs/rapids persists across
        # shell entries (auto-activated below if already there) - only the
        # devShell itself is throwaway, same as everywhere else in this
        # flake. jupyterlab comes from nixpkgs (fast, no multi-minute
        # download) rather than the venv - it doesn't need CUDA itself,
        # just to be able to spawn the registered "rapids" kernel.
        rapids = pkgs.mkShell {
          name = "rapids-devshell";
          packages = with pkgs; [
            python3
            python3Packages.pip
            python3Packages.virtualenv
            python3Packages.jupyterlab
            nodejs
            yarn
            bun
            pnpm
          ] ++ (with pkgsUnfree; [
            cudaPackages.cudatoolkit
            cudaPackages.cuda_nvcc
          ]);
          shellHook = ''
            # nix-ld (modules/core/packages.nix) only covers a pip-installed
            # wheel's *own* initial dynamic loading. RAPIDS' native libs
            # then dlopen() several more .so's themselves from already-
            # running Python (ctypes), which uses plain LD_LIBRARY_PATH
            # instead - confirmed live: `import cudf` got past process
            # startup fine, then failed with "libstdc++.so.6: cannot open
            # shared object file" from inside libcufile's own dlopen call.
            export LD_LIBRARY_PATH="${pkgs.lib.makeLibraryPath [
              pkgs.stdenv.cc.cc.lib
              pkgs.zlib
              pkgs.openssl
              pkgs.curl
              pkgs.ncurses
              pkgs.icu
            ]}:/run/opengl-driver/lib"
            venv="$HOME/.venvs/rapids"
            if [ -d "$venv" ]; then
              # shellcheck disable=SC1091
              source "$venv/bin/activate"
            else
              echo "No RAPIDS venv yet at $venv - first-time setup:"
              echo "  python3 -m venv $venv && source $venv/bin/activate"
              echo "  pip install --extra-index-url=https://pypi.nvidia.com cudf-cu12 cuml-cu12 ipykernel"
              echo '  python -m ipykernel install --user --name rapids --display-name "RAPIDS (CUDA 12.8)"'
            fi
          '';
        };

        developer = pkgs.mkShell {
          name = "developer-devshell";
          packages = [
            pkgsUnfree.vscode
            antigravity-nix.packages.${system}.google-antigravity-ide
          ] ++ (with pkgs; [ gcc cmake ninja pkg-config ripgrep nodejs yarn bun pnpm jdk21 dotnet-sdk ]);
        };

        hip = pkgs.mkShell {
          packages = with pkgs.rocmPackages; [ clr hipcc rocminfo rocm-smi ];
          shellHook = "export HIP_PLATFORM=amd";
        };

        # LaTeX editing/compiling, plus the Python (Jinja2/PyYAML) toolchain
        # that data-driven LaTeX generators (e.g. CVmaker's scripts/build.py)
        # need to render templates before compiling. CVmaker also uses
        # titlesec, enumitem and Spanish hyphenation patterns.
        latexedit = pkgs.mkShell {
          name = "latexedit-devshell";
          packages = with pkgs; [
            (texliveMedium.withPackages (ps: with ps; [
              latexmk titlesec enumitem collection-langspanish
            ]))
            texlivePackages.chktex
            python3
            python3Packages.pip
            python3Packages.virtualenv
            python3Packages.jinja2
            python3Packages.pyyaml
            nodejs
            yarn
            bun
            pnpm
          ];
        };

        # Camoufox: anti-detect browser (custom C++-patched Firefox engine +
        # Playwright stealth wrapper and PySide6/Qt GUI manager).
        # Installed via venv + pip with full native library linkages (GTK3,
        # NSS, NSPR, Wayland, X11, OpenGL, ALSA) supplied via LD_LIBRARY_PATH
        # and nix-ld so both `camoufox fetch` (downloaded Firefox binary) and
        # `camoufox gui` (PySide6 Qt GUI) run out-of-the-box on NixOS.
        camoufox = pkgs.mkShell {
          name = "camoufox-devshell";
          packages = with pkgs; [
            python3
            python3Packages.pip
            python3Packages.virtualenv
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

            venv="$HOME/.venvs/camoufox"
            if [ -d "$venv" ]; then
              # shellcheck disable=SC1091
              source "$venv/bin/activate"
            else
              echo "==> Entorno Camoufox no encontrado en $venv. Configuración inicial:"
              echo "    Creando virtualenv e instalando Camoufox con soporte GUI y GeoIP..."
              python3 -m venv "$venv"
              # shellcheck disable=SC1091
              source "$venv/bin/activate"
              pip install --upgrade pip
              pip install "camoufox[gui,geoip]"
              echo ""
              echo "==> ¡Camoufox configurado con éxito!"
              echo "    - Para abrir el gestor gráfico: camoufox gui"
              echo "    - Para instalar/actualizar el motor manualmente: camoufox fetch"
              echo "    - Para usar en Python:           from camoufox.sync_api import Camoufox"
            fi
          '';
        };

        # Shared browser-automation endpoint for AI coding agents (Claude
        # Code, Antigravity/agy, Codex) to drive a real Firefox via MCP tool
        # calls, instead of each paying for its own browser-use API. A single
        # `mcp-server-playwright --port` process serves MCP over HTTP at
        # 127.0.0.1:8931/mcp; every tool just gets an MCP *client* entry
        # pointing at that URL (see the `cvbrowser` script's own --help and
        # the three config snippets below) - no per-tool browser/API cost.
        #
        # Both `playwright-mcp` (Microsoft's official MCP server) and its
        # Firefox build come straight from nixpkgs (confirmed via
        # `nix build`: every path copied from cache.nixos.org, nothing
        # fetched live from Microsoft's own playwright.dev/Azure CDN the way
        # a plain `npx @playwright/mcp` or `playwright install firefox`
        # would) - this is what "quitar el acceso a Microsoft" turns into in
        # practice: the browser binary is a Nix derivation, not a live
        # download, and `mcp-server-playwright --help` has no
        # telemetry/analytics flag to begin with (there's nothing to opt out
        # of - confirmed by reading the full --help output, not assumed).
        # PLAYWRIGHT_BROWSERS_PATH below points the server at that Nix-built
        # Firefox instead of letting it try to fetch its own.
        #
        # Isolation is process-level, not a container (podman is available
        # system-wide - modules/core/virtualisation.nix - but a plain nix-
        # shell process was the explicit choice here): `cvbrowser start` runs
        # detached with its PID recorded in $XDG_RUNTIME_DIR/cvbrowser/, and
        # `cvbrowser kill` SIGKILLs that PID plus its children (the actual
        # Firefox process tree) the instant anything looks wrong - the whole
        # point of the exercise. The browser uses its own persistent profile
        # under $XDG_DATA_HOME/cvbrowser/firefox-profile-playwright so a human
        # can log in once without exposing or reusing their everyday Firefox
        # profile. `cvbrowser login` launches the exact Playwright-pinned
        # Firefox build without automation for providers that reject automated
        # OAuth browsers; using the system Firefox here can upgrade the profile
        # and make the pinned build refuse to open it afterwards.
        # CVBROWSER_ISOLATED=1 opts back into an in-memory throwaway profile.
        # It is headed by default so the user can watch every agent action
        # (CVBROWSER_HEADLESS=1 for headless instead).
        #
        # Client wiring (run once per tool, after `cvbrowser start`):
        #   Claude Code: claude mcp add --transport http --scope user \
        #     playwright-browser http://127.0.0.1:8931/mcp
        #   Codex (~/.codex/config.toml):
        #     [mcp_servers.playwright]
        #     url = "http://127.0.0.1:8931/mcp"
        #   Antigravity/agy (~/.gemini/config/mcp_config.json or
        #   <workspace>/.agents/mcp_config.json - note the key is
        #   `serverUrl`, NOT `url`; Antigravity's docs say legacy `url`/
        #   `httpUrl` fields are not supported):
        #     { "mcpServers": { "playwright": {
        #         "serverUrl": "http://127.0.0.1:8931/mcp" } } }
        #
        # Fused into `ai` above via inputsFrom (mkAiShell's
        # `extraShells` argument), so `nix develop .#ai` alone already has
        # `cvbrowser` on PATH next to codex/claude-code/agy - no separate
        # `nix develop .#browserAgent` shell needed for normal use. Kept as
        # its own standalone attribute too (same reasoning as `rapids`
        # staying separate from `developer`): a lighter shell for headless/
        browserAgent = pkgs.mkShell {
          name = "browser-agent-devshell";
          packages = [
            cvbrowser
            pkgs.playwright-mcp
            pkgs.curl
            pkgs.nodejs
            pkgs.yarn
            pkgs.bun
            pkgs.pnpm
          ];
        };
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
