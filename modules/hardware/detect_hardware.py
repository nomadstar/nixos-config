"""Collect local facts before Nix evaluation. stdout carries only JSON."""
import argparse
import json
import platform
import re
import subprocess
import sys
from pathlib import Path

SYS = Path("/sys")


def read(path):
    try:
        return path.read_text().strip()
    except OSError:
        return ""


def choose(question, choices):
    print(question, file=sys.stderr)
    for i, label in enumerate(choices, 1):
        print(f"  {i}. {label}", file=sys.stderr)
    while True:
        print("Elige un número (q para cancelar): ", end="", file=sys.stderr, flush=True)
        answer = sys.stdin.readline()
        if not answer or answer.strip() == "q":
            raise ValueError("Falta confirmar el hardware. Ejecuta ./actualizar --detectar en una terminal.")
        if answer.strip() in map(str, range(1, len(choices) + 1)):
            return choices[int(answer) - 1]


def mounted(root, name):
    path = root / name.lstrip("/")
    row = subprocess.run(["findmnt", "-n", "-o", "FSTYPE,UUID", "-M", str(path)],
                         capture_output=True, text=True)
    if row.returncode == 1 and name == "/home":
        return None
    fields = row.stdout.split()
    expected = "vfat" if name == "/boot" else "ext4"
    if row.returncode or len(fields) != 2 or fields[0] != expected or not re.fullmatch("[0-9A-Fa-f-]+", fields[1]):
        raise ValueError(f"Comprueba el montaje de {path} ({expected} con UUID). No se adivinan particiones.")
    return fields[1]


# PCI aliases from the Linux intel_vpu and amdxdna modules. A generic
# accelerator class also includes non-neural devices, e.g. crypto engines.
NPU_PCI = {
    "8086": ("intel", {"d71d", "fd3e", "b03e", "643e", "ad1d", "7d1d"}),
    "1022": ("amd", {"1b0c", "1b0b", "17f3", "17f2", "17f0", "1502"}),
}
NPU_DRIVERS = {"intel_vpu": "intel", "ivpu": "intel", "amdxdna": "amd"}


def accelerators():
    found = []
    for dev in sorted((SYS / "bus/pci/devices").glob("*")):
        vendor = read(dev / "vendor").removeprefix("0x")
        chip = read(dev / "device").removeprefix("0x")
        driver = (dev / "driver").resolve().name
        brand, ids = NPU_PCI.get(vendor, (None, ()))
        kind = NPU_DRIVERS.get(driver) or (brand if chip in ids else None)
        if kind or (dev / "accel").exists() or read(dev / "class").startswith("0x12"):
            found.append(dict(kind=kind, pci=dev.name, device=f"{vendor}:{chip}"))
    # Some platforms expose an accelerator without a PCI parent.
    for node in sorted((SYS / "class/accel").glob("accel[0-9]*")):
        dev = (node / "device").resolve()
        if not any(d["pci"] == dev.name for d in found):
            found.append(dict(kind=NPU_DRIVERS.get((dev / "driver").resolve().name),
                              pci=dev.name, device=node.name))
    return found


def model_npu(name):
    catalog = json.loads(Path(__file__).with_name("npu-models.json").read_text())
    name = re.sub(r"\((?:R|TM)\)|[®™]", "", name, flags=re.I)
    name = " ".join(name.lower().split()).replace(" processor ", " ")
    name = re.split(r" (?:w/|with|@|processor|cpu|\d+-core)(?: |$)", name)[0]
    for vendor, models in catalog.items():
        if name in map(str.lower, models):
            return vendor
    return None


def npu_support(f, ask):
    devices = f["accelerators"]
    found = {d["kind"] for d in devices if d["kind"]}
    expected = model_npu(f["processor"])
    if not devices and not expected and not f["processor"]:
        label = ask("No se pudo leer el modelo. ¿Qué indica el sticker o la ficha de la CPU?",
                    ["Intel AI Boost", "AMD Ryzen AI", "sin NPU o no sé"])
        if label != "sin NPU o no sé":
            expected = label.split()[0].lower()
    if expected and expected not in found:
        answer = ask(f"{f['processor']} incluye NPU {expected}, pero no aparece en PCI. "
                     "¿Está habilitada en UEFI?", ["sí", "no", "no sé"])
        if answer == "sí":
            found.add(expected)
    for device in devices:
        if not device["kind"]:
            answer = ask(f"Acelerador {device['device']} sin identificar. ¿Qué dice la ficha del equipo?",
                         ["Intel AI Boost", "AMD XDNA", "otra o no sé"])
            if answer in ("Intel AI Boost", "AMD XDNA"):
                found.add(answer.split()[0].lower())
    return sorted(found)


def scan(root):
    proc = subprocess.run(["detect-gpu"], capture_output=True, text=True)
    if proc.returncode not in (0, 2):
        raise ValueError(proc.stderr)
    gpus = json.loads(proc.stdout)["gpus"]
    for gpu in gpus:
        pci = SYS / "bus/pci/devices" / gpu["pciAddress"]
        gpu["boot"] = read(pci / "boot_vga") == "1"
        gpu["driver"] = (pci / "driver").resolve().name if (pci / "driver").exists() else ""
    dmi = SYS / "class/dmi/id"
    cpu = read(Path("/proc/cpuinfo"))
    processor = next((l.partition(":")[2].strip() for l in cpu.splitlines() if l.startswith("model name")), "")
    panels = []
    for port in (SYS / "class/drm").glob("card*-*"):
        name = port.name.split("-", 1)[1]
        if re.fullmatch(r"(eDP|LVDS|DSI)-\d+", name) and read(port / "status") == "connected":
            panels.append(name)
    drivers = {(dev / "driver").resolve().name for dev in (SYS / "bus/pci/devices").glob("*")}
    return dict(processor=processor, accelerators=accelerators(),
                arch=platform.machine(), model=read(dmi / "product_name"),
                chassis=read(dmi / "chassis_type"), gpus=gpus,
                cpu="amd" if "AuthenticAMD" in cpu else "intel" if "GenuineIntel" in cpu else "",
                battery=any(read(p / "type") == "Battery" and read(p / "scope") != "Device"
                            and read(p / "present") != "0" and not p.name.startswith("hid-")
                            for p in (SYS / "class/power_supply").glob("*")),
                backlight=any((SYS / "class/backlight").glob("*")), panels=sorted(panels),
                mt7921="mt7921e" in drivers, cardReader="rtsx_pci" in drivers,
                mounts={m: mounted(root, m) for m in ("/", "/boot", "/home")})


def bus(gpu):
    m = re.fullmatch(r"0000:([0-9a-f]{2}):([0-9a-f]{2})\.([0-7])", gpu["pciAddress"])
    if not m:
        raise ValueError("Dirección PRIME fuera del dominio PCI compatible.")
    return "PCI:" + ":".join(str(int(n, 16)) for n in m.groups())


def classify(f, ask=choose):
    if f["arch"] != "x86_64":
        raise ValueError(f"Arquitectura {f['arch']}: este flake solo empaqueta x86_64-linux.")
    cpu = f["cpu"] or ask("¿Qué indica la etiqueta del procesador?", ["intel", "amd"])
    panel = f["panels"][0] if len(f["panels"]) == 1 else None
    if len(f["panels"]) > 1:
        panel = ask("¿Qué panel interno usas al iniciar sesión?", f["panels"])
    mobile = f["chassis"] in {"8", "9", "10", "14", "30", "31", "32"}
    fixed = f["chassis"] in {"3", "4", "5", "6", "7", "13", "15", "16", "35", "36"}
    if (mobile and (panel or f["battery"])) or (not fixed and panel and f["battery"]):
        portable = True
    elif fixed and not (panel or f["battery"]):
        portable = False
    else:
        portable = ask(f"¿Dónde estoy? Modelo {f['model']}, chasis {f['chassis']}, "
                       f"batería {f['battery']}, panel {panel}, brillo {f['backlight']}. "
                       "Revisa la etiqueta del equipo.", ["portátil", "fijo"]) == "portátil"

    # Prefer exact topologies. Never infer a compute GPU from the CPU or chassis.
    gpus = f["gpus"]
    intel = [g for g in gpus if g["vendor"] == "intel" and g["pciAddress"] == "0000:00:02.0"]
    radeon = [g for g in gpus if g["vendor"] == "amd"]
    nv = [g for g in gpus if g["vendor"] == "nvidia"]
    hybrid = len(gpus) == 2 and len(intel) == len(nv) == 1
    amd_pair = len(gpus) == 2 and len(radeon) == len(nv) == 1
    if hybrid and intel[0]["boot"] and not nv[0]["boot"]:
        mode = "prime"
    elif len(gpus) == 1 and gpus[0]["vendor"] == "amd" and gpus[0]["pciDevice"] == "7590":
        mode = "radeon"
    elif len(gpus) == len(radeon) == 1 and cpu == "amd" and model_npu(f["processor"]) == "amd" and portable:
        mode = ask("¿La Radeon está integrada en el procesador Ryzen o es una tarjeta dedicada?",
                   ["apu-amd", "radeon", "básico"])
    elif len(gpus) == len(intel) == 1 and not portable:
        mode = "intel"
    else:
        options = []
        if hybrid:
            options.append("prime")
        if amd_pair:
            options.append("prime-amd")
        if len(gpus) == 1 and intel:
            options.append("intel")
        if len(gpus) == 1 and nv:
            options.append("nvidia")
        if len(gpus) == 1 and gpus[0]["vendor"] == "amd":
            options.extend(["radeon", "apu-amd"])
        if not options and gpus:
            # Multiple adapters with no unique offload pair. Select a vendor
            # only when the user can identify the primary display adapter.
            if intel:
                options.append("intel")
            if radeon:
                options.extend(["radeon", "apu-amd"])
        options.append("básico")
        mode = ask(f"¿Qué GPU tienes? {f['model']}, CPU {cpu}, PCI {gpus}. "
                   "Comprueba las etiquetas Intel, AMD Radeon o NVIDIA. "
                   "prime = Intel + NVIDIA, prime-amd = Radeon integrada + NVIDIA; básico = sin cómputo ni Ollama.", options)
    return dict(npus=npu_support(f, ask), cpu=cpu, portable=portable,
                battery=f["battery"], panel=panel, backlight=f["backlight"],
                mt7921=f["mt7921"], cardReader=f["cardReader"], mounts=f["mounts"], mode=mode,
                gfx1200=mode == "radeon" and len(gpus) == 1 and gpus[0]["pciDevice"] == "7590",
                intelBus=bus(intel[0]) if mode == "prime" else None,
                amdBus=bus(radeon[0]) if mode == "prime-amd" else None,
                nvidiaBus=bus(nv[0]) if mode in ("prime", "prime-amd") else None)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", type=Path, default=Path("/"))
    args = parser.parse_args()
    facts = scan(args.root.resolve())
    print(json.dumps(facts, ensure_ascii=False), file=sys.stderr)
    print(json.dumps(classify(facts), ensure_ascii=False, sort_keys=True))


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError) as exc:
        sys.exit(str(exc))
