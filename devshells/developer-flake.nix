{ pkgs, pkgsUnfree, antigravity-nix, system }:

let
  ide = antigravity-nix.packages.${system}.google-antigravity-ide;
  # Avoid Hyprland crashes during EGL buffer import on hybrid graphics.
  antigravity = pkgs.symlinkJoin {
    name = "antigravity-ide-software-rendering";
    paths = [ ide ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram "$out/bin/antigravity-ide" --add-flags "--disable-gpu"
    '';
  };
in
pkgs.mkShell {
  name = "developer-devshell";
  packages = [
    pkgsUnfree.vscode
    antigravity
  ] ++ (with pkgs; [ gcc cmake ninja pkg-config ripgrep nodejs yarn bun pnpm jdk21 dotnet-sdk ]);
}
