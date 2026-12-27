{ browserAgent }:

# Keep the browser/Node toolchain as the default `nix develop`
# environment; named shells only add to it through inputsFrom.
browserAgent
