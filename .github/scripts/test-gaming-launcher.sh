#!/usr/bin/env bash
set -euo pipefail
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
mkdir -p "$root/bin" "$root/state"
export PATH="$root/bin:$PATH"
export XDG_STATE_HOME="$root/state" DISPLAY= LIBGL_ALWAYS_SOFTWARE=1
unset GALLIUM_DRIVER
export CALLS="$root/calls"
cat > "$root/bin/systemctl" <<'MOCK'
#!/usr/bin/env bash
[[ "$*" == 'is-active --quiet docker.service' && "${DOCKER_ACTIVE:-0}" == 1 ]]
MOCK
cat > "$root/bin/docker" <<'MOCK'
#!/usr/bin/env bash
# The wrapper may check availability, but may not contact Docker unprivileged.
exit 99
MOCK
cat > "$root/bin/sudo" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$CALLS"
case "$*" in
    '-n /usr/bin/docker --host=unix:///run/docker.sock ps --quiet')
        printf '%s' "${DOCKER_CONTAINERS:-}" ;;
    '-n /usr/bin/docker --host=unix:///run/docker.sock stop --time 30 '*)
        [[ "${FAIL_STOP:-0}" != 1 ]] ;;
    '-n /usr/bin/systemctl stop docker.service') ;;
    *) exit 97 ;;
esac
MOCK
cat > "$root/bin/jagex-launcher" <<'MOCK'
#!/usr/bin/env bash
printf 'launcher %s renderer=%s integration=%s\n' "$*" "${GALLIUM_DRIVER:-}" "$DESKTOPINTEGRATION" >> "$CALLS"
MOCK
chmod +x "$root/bin/"*
wrapper=.config/ansible/files/rdp/jagex-gaming.sh

: > "$CALLS"
DOCKER_ACTIVE=0 bash "$wrapper"
test "$(cat "$CALLS")" = 'launcher  renderer=llvmpipe integration=false'

: > "$CALLS"
DOCKER_ACTIVE=1 DOCKER_CONTAINERS=$'abc123\ndef456\n' bash "$wrapper" --test
diff -u - "$CALLS" <<'EXPECTED'
-n /usr/bin/docker --host=unix:///run/docker.sock ps --quiet
-n /usr/bin/docker --host=unix:///run/docker.sock stop --time 30 abc123 def456
-n /usr/bin/systemctl stop docker.service
launcher --test renderer=llvmpipe integration=false
EXPECTED

: > "$CALLS"
DOCKER_ACTIVE=1 DOCKER_CONTAINERS= bash "$wrapper"
if grep -q 'stop --time' "$CALLS"; then exit 1; fi
grep -Fx -- '-n /usr/bin/systemctl stop docker.service' "$CALLS"
grep -F 'launcher ' "$CALLS"

: > "$CALLS"
if DOCKER_ACTIVE=1 DOCKER_CONTAINERS=abc123 FAIL_STOP=1 bash "$wrapper"; then
    echo 'Launch should have been canceled on Docker stop failure' >&2
    exit 1
fi
if grep -Eq 'launcher |systemctl stop' "$CALLS"; then exit 1; fi

: > "$CALLS"
LIBGL_ALWAYS_SOFTWARE=0 DOCKER_ACTIVE=0 bash "$wrapper"
grep -Fx 'launcher  renderer= integration=false' "$CALLS"
echo 'Gaming launcher: idle, running, empty, failed stop and hardware paths verified.'
