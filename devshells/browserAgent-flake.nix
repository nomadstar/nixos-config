{ pkgs, cvbrowser }:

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
# ai-flake.nix also includes this shell via inputsFrom.
pkgs.mkShell {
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
}
