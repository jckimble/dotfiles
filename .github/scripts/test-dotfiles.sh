#!/usr/bin/env bash
set -euo pipefail
root=$(pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Native container installation must preserve credentials and never need sudo.
mkdir -p "$tmp/container" "$tmp/bin"
printf '#!/bin/sh\nexit 99\n' > "$tmp/bin/sudo"
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/vim"
chmod +x "$tmp/bin/"*
HOME="$tmp/container" git config --global credential.helper 'codespaces-test-helper'
HOME="$tmp/container" git config --global user.email 'existing@example.invalid'
HOME="$tmp/container" PATH="$tmp/bin:$PATH" CODESPACES=true bash install.sh
test -f "$tmp/container/.zshrc"
test -f "$tmp/container/.vimrc"
test ! -e "$tmp/container/.config/systemd"
test ! -e "$tmp/container/.config/ansible"
test "$(HOME="$tmp/container" git config --global credential.helper)" = codespaces-test-helper
test "$(HOME="$tmp/container" git config --global user.email)" = existing@example.invalid
HOME="$tmp/container" PATH="$tmp/bin:$PATH" CODESPACES=true bash install.sh
# Only fully pushed, old clean repositories may be archived.
mkdir "$tmp/home"
git init --bare -q -b master "$tmp/origin.git"
git clone -q "$tmp/origin.git" "$tmp/home/pushed"
git -C "$tmp/home/pushed" config user.name CI
git -C "$tmp/home/pushed" config user.email ci@example.invalid
printf 'tracked\n' > "$tmp/home/pushed/file"
git -C "$tmp/home/pushed" add file
git -C "$tmp/home/pushed" commit -qm initial
git -C "$tmp/home/pushed" push -q -u origin master
git clone -q "$tmp/origin.git" "$tmp/home/unpushed"
git -C "$tmp/home/unpushed" config user.name CI
git -C "$tmp/home/unpushed" config user.email ci@example.invalid
git -C "$tmp/home/unpushed" commit -qm local --allow-empty
git clone -q "$tmp/origin.git" "$tmp/home/no-upstream"
git -C "$tmp/home/no-upstream" switch -qc local
git clone -q "$tmp/origin.git" "$tmp/home/dirty"
printf 'untracked\n' > "$tmp/home/dirty/new"
git clone -q "$tmp/origin.git" "$tmp/home/keep"
touch "$tmp/home/keep/.keep"
find "$tmp/home" -exec touch -t 202001010000 {} +
HOME="$tmp/home" bash .local/bin/git-clean
test ! -e "$tmp/home/pushed"
test -n "$(find "$tmp/home/.local/state/dotfiles/git-quarantine" -name repository -type d)"
for repo in unpushed no-upstream dirty keep; do test -d "$tmp/home/$repo/.git"; done
# Docker cleanup must never prune volumes, stopped containers, or all tagged images.
cat >"$tmp/bin/docker" <<'SH'
#!/bin/sh
if [ "$*" = 'context show' ]; then echo default; else printf '%s\n' "$*" >> "$DOCKER_TEST_LOG"; fi
SH
chmod +x "$tmp/bin/docker"
DOCKER_TEST_LOG="$tmp/docker.log" PATH="$tmp/bin:$PATH" bash .local/bin/docker-clean
grep -Fx 'image prune -f --filter until=168h' "$tmp/docker.log"
grep -Fx 'builder prune -f --filter until=168h --keep-storage 2GB' "$tmp/docker.log"
test "$(wc -l < "$tmp/docker.log")" -eq 2
# Verify provisioning is skipped for unchanged system configuration and deferred
# without interactive sudo. Stub the privileged operation, not the logic.
mkdir -p "$tmp/provision/.config/ansible"
touch "$tmp/provision/.config/ansible/site.yml"
cat >"$tmp/bin/yadm" <<'SH'
#!/bin/sh
cat "$TEST_REVISION"
SH
cat >"$tmp/bin/sudo" <<'SH'
#!/bin/sh
test "${ALLOW_SUDO:-no}" = yes
SH
cat >"$tmp/bin/ansible-playbook" <<'SH'
#!/bin/sh
echo called >> "$TEST_APPLY_LOG"
SH
chmod +x "$tmp/bin/"*
export TEST_REVISION="$tmp/revision" TEST_APPLY_LOG="$tmp/apply.log"
export HOME="$tmp/provision" PATH="$tmp/bin:$PATH" XDG_STATE_HOME="$tmp/state"
printf 'r1\n' > "$TEST_REVISION"
ALLOW_SUDO=yes bash "$root/.config/yadm/apply-system"
ALLOW_SUDO=yes bash "$root/.config/yadm/apply-system"
test "$(wc -l < "$TEST_APPLY_LOG")" -eq 1
printf 'r2\n' > "$TEST_REVISION"
ALLOW_SUDO=no bash "$root/.config/yadm/apply-system"
test "$(wc -l < "$TEST_APPLY_LOG")" -eq 1
ALLOW_SUDO=yes bash "$root/.config/yadm/apply-system"
test "$(wc -l < "$TEST_APPLY_LOG")" -eq 2
echo 'Container installation, cleanup safety and provisioning deferral verified.'
