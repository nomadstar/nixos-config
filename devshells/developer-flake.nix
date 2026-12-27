{ pkgs, pkgsUnfree, antigravity-nix, system }:

pkgs.mkShell {
  name = "developer-devshell";
  packages = [
    pkgsUnfree.vscode
    antigravity-nix.packages.${system}.google-antigravity-ide
  ] ++ (with pkgs; [ gcc cmake ninja pkg-config ripgrep nodejs yarn bun pnpm jdk21 dotnet-sdk ]);
}
