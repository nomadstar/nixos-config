{
  pkgs,
  pkgsUnfree,
  pkgsUnstable,
  system,
  userPython,
  copilotPkg,
  claude-code,
  antigravity-nix,
  codexPkg,
  hermesPkg,
  hermesOllama,
  orcaPkg,
  agentBinary,
  browserAgent,
  camoufox,
}:

pkgs.mkShell {
  name = "ai-devshell";
  inputsFrom = [ browserAgent camoufox ];
  packages =
    [ copilotPkg ]
    ++ (with pkgs; [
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
    ++ (with pkgsUnfree; [
      orcaPkg
      cursor-cli
      kiro-cli
      (agentBinary "kilo" "kilocode" "7.10.0"
        "sha512-ne9xkys3Xf/91vTFAufJ8L9FTJuTazxPrkj9KtEys2pU6arhPJgD6tyqt6vbVBUqKpJsFfX1aTVCsH+RFxKOnw==")
    ]);

  shellHook = ''
    export LD_LIBRARY_PATH="${pkgs.libgbm}/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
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
}
