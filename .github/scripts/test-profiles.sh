#!/usr/bin/env bash
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Evaluate the exact production selectors for typical Crostini, AVF, and containers.
# No system provisioning is performed in these simulated profiles.
/usr/bin/python3 - "$tmp/profiles.yml" <<'PY'
import sys
import yaml
with open(".config/ansible/site.yml") as stream:
    variables = yaml.safe_load(stream)[0]["vars"]
profiles = [
    ("Chromebook", {"env": {}, "virtualization_type": "lxc", "kernel": "6.6", "user_id": "developer"}, False, False),
    ("AVF", {"env": {}, "virtualization_type": "kvm", "kernel": "6.1-android", "user_id": "droid"}, False, True),
    ("Codespaces", {"env": {"CODESPACES": "true"}, "virtualization_type": "kvm", "kernel": "6.1", "user_id": "vscode"}, True, False),
    ("Docker", {"env": {}, "virtualization_type": "docker", "kernel": "6.1", "user_id": "vscode"}, True, False),
    ("Podman", {"env": {}, "virtualization_type": "podman", "kernel": "6.1", "user_id": "vscode"}, True, False),
]
tasks = [{"name": name, "vars": {"ansible_facts": facts, "expected_container": container, "expected_avf": avf}, "ansible.builtin.assert": {"that": ["(dotfiles_container | bool) == expected_container", "(dotfiles_avf | bool) == expected_avf"]}} for name, facts, container, avf in profiles]
with open(sys.argv[1], "w") as stream:
    yaml.safe_dump([{"hosts": "localhost", "connection": "local", "gather_facts": False, "vars": variables, "tasks": tasks}], stream)
PY
ansible-playbook -i localhost, "$tmp/profiles.yml"
mkdir -p "$tmp/home/.config/Code/User"
settings="$tmp/home/.config/Code/User/settings.json"
printf '{\n // existing setting\n "editor.fontSize": 16,\n}\n' > "$settings"
HOME="$tmp/home" /usr/bin/python3 .config/ansible/files/configure-avf-code.py
test -z "$(HOME="$tmp/home" /usr/bin/python3 .config/ansible/files/configure-avf-code.py)"
/usr/bin/python3 - "$settings" <<'PY'
import json
import sys
from pathlib import Path
p = Path(sys.argv[1])
data = json.loads(p.read_text())
assert data["editor.fontSize"] == 16
assert data["dev.containers.dockerPath"] == "podman"
assert data["dev.containers.dockerComposePath"] == "podman-compose"
assert "// existing setting" in p.with_name("settings.json.pre-dotfiles-podman").read_text()
PY
echo 'Profile selection and AVF VS Code settings verified.'
