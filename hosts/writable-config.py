"""Install writable defaults and keep per-file copies for three-way comparisons."""
import json
import os
from pathlib import Path
import sys
import tempfile


def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        tmp.write(data)
    os.replace(tmp.name, path)


def install(name, data):
    target, previous = root / name, state / name
    if target.is_symlink() or not target.parent.resolve().is_relative_to(root):
        print(f"Keeping custom link for {target}")
        return
    if not target.exists():
        write(target, data)
    elif target.is_file():
        local = target.read_bytes()
        if local != data:
            if previous.is_file() and local == previous.read_bytes():
                write(target, data)
            elif not previous.exists() or previous.read_bytes() != data:
                print(f"Keeping local {target}. New default at {previous}")
    write(previous, data)


manifest, root, state = map(Path, sys.argv[1:])
root = root.resolve()
for name, source in json.loads(manifest.read_text()).items():
    source = Path(source)
    if source.is_dir():
        if (root / name).is_symlink():
            continue
        for item in source.rglob("*"):
            if item.is_file() and not item.is_symlink():
                install(Path(name) / item.relative_to(source), item.read_bytes())
    else:
        install(name, source.read_bytes())
