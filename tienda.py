"""Manage optional packages in the local Nix dev shells."""
import fcntl
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parent
MANIFEST = ROOT / "shell-packages.json"
STATE = Path(os.getenv("XDG_STATE_HOME") or Path.home() / ".local/state")
HELP = """Tienda local · Nix
  listar                    Ver entornos y paquetes añadidos
  buscar TEXTO              Buscar nombres en nixpkgs
  agregar SHELL PAQUETE…    Construir y guardar
  quitar SHELL PAQUETE…     Retirar extras de la tienda
  actualizar                Ejecutar actualizar --todo sin activar NixOS
  salir                     Cerrar
Ejemplo   agregar developer jq yq-go"""


def evaluate(attr):
    return json.loads(subprocess.check_output(
        ["nix", "eval", "--no-update-lock-file", "--json", ".#" + attr],
        cwd=ROOT, text=True))


def save(data):
    with tempfile.NamedTemporaryFile("w", dir=ROOT, delete=False) as tmp:
        json.dump(data, tmp, indent=2, sort_keys=True)
        tmp.write("\n")
    os.replace(tmp.name, MANIFEST)


def change(action, shell, names, data):
    selected = set(data.get(shell, []))
    if action == "agregar":
        selected.update(names)
    else:
        missing = set(names) - selected
        if missing:
            raise ValueError("No figura en los extras: " + ", ".join(sorted(missing)))
        selected.difference_update(names)
    if sorted(selected) == data.get(shell, []):
        print("Sin cambios.")
        return
    if selected:
        data[shell] = sorted(selected)
    else:
        data.pop(shell, None)
    # Evaluate the candidate in memory. Never interpolate user input as Nix code.
    expr = """let
      flake = builtins.getFlake (toString ./.);
      extras = builtins.fromJSON (builtins.getEnv "SHOP_EXTRAS");
    in (flake.lib.shellsWithExtras extras).${builtins.getEnv "SHOP_SHELL"}"""
    subprocess.run(["nix", "build", "--no-link", "--no-update-lock-file",
                    "--impure", "--expr", expr], cwd=ROOT, check=True,
                   env=dict(os.environ, SHOP_EXTRAS=json.dumps(data), SHOP_SHELL=shell))
    save(data)
    print(f"Guardado. Abre una sesión nueva con nix develop {ROOT}#{shell}")


def run(args):
    if not args or args[0] in ("ayuda", "--help", "-h"):
        print(HELP)
        return
    if args == ["actualizar"]:
        subprocess.run([ROOT / "actualizar", "--todo"], check=True)
        return
    if len(args) == 2 and args[0] == "buscar":
        matches = [n for n in evaluate("lib.catalog") if args[1].casefold() in n.casefold()]
        print("  ".join(matches[:60]))
        print(f"{len(matches)} coincidencias. Se muestran hasta 60 atributos.")
        return
    if args != ["listar"] and (len(args) < 3 or args[0] not in ("agregar", "quitar")):
        raise ValueError(HELP)
    state = STATE / "nixos-config/actualizar"
    state.mkdir(parents=True, exist_ok=True)
    with (state / "lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise ValueError("Hay otra actualización o edición en curso. Inténtalo cuando termine.") from None
        data = json.loads(MANIFEST.read_text())
        shells = json.loads(subprocess.check_output(
            ["nix", "eval", "--no-update-lock-file", "--json",
             ".#devShells.x86_64-linux", "--apply", "builtins.attrNames"], cwd=ROOT))
        if args == ["listar"]:
            for name in shells:
                print(f"{name:16} {' '.join(data.get(name, [])) or '—'}")
            return
        action, shell, *names = args
        if shell not in shells:
            raise ValueError("Entorno desconocido. Usa listar.")
        if any(not re.fullmatch(r"[\w+-]+(?:\.[\w+-]+)*", n) for n in names):
            raise ValueError("Usa nombres de atributos, por ejemplo python3Packages.numpy")
        try:
            change(action, shell, names, data)
        except subprocess.CalledProcessError:
            raise ValueError(f"No se pudo construir {shell}. Se conserva la selección anterior.") from None


if __name__ == "__main__":
    interactive = len(sys.argv) == 1
    if interactive:
        print(HELP)
    while True:
        try:
            args = shlex.split(input("tienda > ")) if interactive else sys.argv[1:]
            if args == ["salir"]:
                break
            run(args)
        except (EOFError, KeyboardInterrupt):
            break
        except (OSError, ValueError, subprocess.CalledProcessError) as error:
            print(f"Error: {error}", file=sys.stderr)
            if not interactive:
                sys.exit(1)
        if not interactive:
            break
