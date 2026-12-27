{ pkgs }:

# LaTeX editing/compiling, plus the Python (Jinja2/PyYAML) toolchain
# that data-driven LaTeX generators (e.g. CVmaker's scripts/build.py)
# need to render templates before compiling. CVmaker also uses
# titlesec, enumitem and Spanish hyphenation patterns.
pkgs.mkShell {
  name = "latexedit-devshell";
  packages = with pkgs; [
    (texliveMedium.withPackages (ps: with ps; [
      latexmk titlesec enumitem collection-langspanish
    ]))
    texlivePackages.chktex
    nodejs
    yarn
    bun
    pnpm
  ];
}
