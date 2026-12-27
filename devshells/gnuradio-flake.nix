{ radioPkgs }:

radioPkgs.mkShell {
  packages = [ radioPkgs.gnuradio ];
}
