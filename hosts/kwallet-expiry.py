"""Notify about local KWallet keys, using only public GnuPG records."""
from datetime import date, datetime
from pathlib import Path
import subprocess
import sys


def records(*args):
    result = subprocess.run(
        ["gpg", "--batch", "--no-auto-check-trustdb", "--with-colons", *args],
        capture_output=True, text=True, check=True,
    )
    return [line.split(":") for line in result.stdout.splitlines()]


def reminder(rows, today):
    keys = [r for r in rows if r[0] == "pub" or (r[0] == "sub" and "e" in r[11])]
    if not keys or keys[0][1] in ("r", "d"):
        return "Revisa la clave GPG de KWallet. Está revocada o deshabilitada."
    dates = [int(r[6]) for r in keys if r[6] and r[1] not in ("r", "d")]
    if not dates:
        return None
    expiry = datetime.fromtimestamp(min(dates)).date()
    days = (expiry - today).days
    if days > 30:
        return None
    when = expiry.strftime("%d/%m/%Y")
    action = "Renueva la clave y su subclave de cifrado. Consulta keys/README.md en nixos-config."
    if days < 0:
        return f"Tu clave GPG venció el {when}. {action}"
    if days == 0:
        return f"Tu clave GPG vence hoy. {action}"
    return f"Tu clave GPG vence el {when} (en {days} días). {action}"


def fingerprint(path):
    return next(r[9] for r in records("--show-keys", str(path)) if r[0] == "fpr")


if __name__ == "__main__":
    # Accepts one key file or a directory of *.asc files. Keys without a
    # private half on this machine belong to other installations: skip them.
    target = Path(sys.argv[1])
    files = sorted(target.glob("*.asc")) if target.is_dir() else [target]
    for path in files:
        fpr = fingerprint(path)
        try:
            records("--list-secret-keys", fpr)
        except subprocess.CalledProcessError:
            continue
        # Public import also carries revocations published through the repository.
        subprocess.run(["gpg", "--batch", "--import", str(path)], capture_output=True)
        try:
            message = reminder(records("--list-keys", fpr), date.today())
        except subprocess.CalledProcessError:
            message = "No se pudo consultar la clave GPG de KWallet. Revisa gpg --list-secret-keys."
        if message:
            subprocess.run(["notify-send", "-a", "KWallet", "-u", "critical",
                            "KWallet · Clave GPG", message], check=True)
