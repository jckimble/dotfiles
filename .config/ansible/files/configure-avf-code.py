#!/usr/bin/env python3
"""Update only the two local Dev Containers engine settings, preserving a backup."""
import json
import os
from pathlib import Path
import shutil
import tempfile

import json5

path = Path.home() / ".config/Code/User/settings.json"
path.parent.mkdir(parents=True, exist_ok=True)
settings = json5.loads(path.read_text()) if path.exists() else {}
if not isinstance(settings, dict):
    raise ValueError("VS Code settings must contain a JSON object")
desired = {
    "dev.containers.dockerPath": "podman",
    "dev.containers.dockerComposePath": "podman-compose",
}
if any(settings.get(k) != v for k, v in desired.items()):
    backup = path.with_name("settings.json.pre-dotfiles-podman")
    if path.exists() and not backup.exists():
        shutil.copy2(path, backup)
    settings.update(desired)
    with tempfile.NamedTemporaryFile("w", dir=path.parent, delete=False) as handle:
        json.dump(settings, handle, indent=2, ensure_ascii=False)
        handle.write("\n")
        temp = Path(handle.name)
    os.replace(temp, path)
    print("Updated VS Code Podman settings")
