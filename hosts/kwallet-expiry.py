"""Notify about the local KWallet key, using only public GnuPG records."""
from datetime import date, datetime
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


if __name__ == "__main__":
    fingerprint = next(r[9] for r in records("--show-keys", sys.argv[1]) if r[0] == "fpr")
    try:
        message = reminder(records("--list-keys", fingerprint), date.today())
    except subprocess.CalledProcessError:
        message = "No se pudo consultar la clave GPG de KWallet. Revisa gpg --list-secret-keys."
    if message:
        subprocess.run(["notify-send", "-a", "KWallet", "-u", "critical",
                        "KWallet · Clave GPG", message], check=True)
