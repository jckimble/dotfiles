#!/usr/bin/env bash
set -euo pipefail
bash .github/scripts/test-gaming-launcher.sh
name=dotfiles-rdp-ci
bash .github/scripts/test-render-device.sh
client_pid=
client_env=$(mktemp)
cleanup() {
    if [[ -n "$client_pid" ]]; then
        kill -- "-$client_pid" 2>/dev/null || true
    fi
    docker rm -f "$name" >/dev/null 2>&1 || true
    rm -f "$client_env"
}
diagnostics() {
    docker exec "$name" journalctl --no-pager -u xrdp -u xrdp-sesman -n 120 || true
    docker exec "$name" bash -c 'cat /home/rdptest/.xorgxrdp.*.log /home/rdptest/.local/state/dotfiles/rdp-audio.log 2>/dev/null || true' || true
}
trap cleanup EXIT
trap diagnostics ERR

# Disposable, privileged test container runs real systemd and PAM/logind.
docker run -d --name "$name" --privileged --cgroupns=host \
    -e ANSIBLE_INJECT_FACT_VARS=false \
    --tmpfs /run --tmpfs /run/lock \
    -v /sys/fs/cgroup:/sys/fs/cgroup:rw \
    -p 127.0.0.1:13389:3389 archlinux:base /sbin/init

for _ in {1..30}; do
    if docker exec "$name" systemctl is-active systemd-logind >/dev/null 2>&1; then
        break
    fi
    sleep 2
done
docker exec "$name" systemctl is-active systemd-logind
docker exec "$name" pacman-key --init
docker exec "$name" pacman-key --populate archlinux
docker exec "$name" pacman -Syu --noconfirm --needed ansible-core sudo curl openssl diffutils xorg-xrandr xdotool xclip
docker exec "$name" useradd -m -U rdptest
password=$(openssl rand -hex 16)
printf 'rdptest:%s\n' "$password" | docker exec -i "$name" chpasswd
docker exec "$name" bash -c 'echo "rdptest ALL=(ALL:ALL) NOPASSWD: ALL" > /etc/sudoers.d/00-ci-bootstrap; chmod 0440 /etc/sudoers.d/00-ci-bootstrap'
docker exec "$name" mkdir -p /home/rdptest/.config
docker cp .config/ansible "$name:/home/rdptest/.config/ansible"
docker exec "$name" mkdir -p /home/rdptest/.config/systemd/user
docker cp .config/systemd/user/yadm-sync.timer "$name:/home/rdptest/.config/systemd/user/yadm-sync.timer"
docker cp .config/systemd/user/yadm-sync.service "$name:/home/rdptest/.config/systemd/user/yadm-sync.service"
docker cp .zshrc "$name:/home/rdptest/.zshrc"
docker exec "$name" chown -R rdptest:rdptest /home/rdptest

# Explicitly enable the normally VM-only profile for this systemd container.
playbook=(runuser -u rdptest -- ansible-playbook /home/rdptest/.config/ansible/site.yml -e dotfiles_arch_rdp=true)
docker exec "$name" "${playbook[@]}" --syntax-check
docker exec "$name" "${playbook[@]}"
docker exec "$name" rm /etc/sudoers.d/00-ci-bootstrap
docker exec "$name" runuser -u rdptest -- sudo -k
docker exec "$name" runuser -u rdptest -- sudo -n true
docker exec "$name" cp /etc/pacman.conf /tmp/pacman-before-repeat.conf
docker exec "$name" "${playbook[@]}" | tee /tmp/dotfiles-rdp-repeat.log
docker exec "$name" diff -u /tmp/pacman-before-repeat.conf /etc/pacman.conf
grep -Eq 'changed=0 .*failed=0' /tmp/dotfiles-rdp-repeat.log

# The synchronization timer must already run before the desktop user logs in.
check_sync_timer() {
    docker exec "$name" bash -c '
      set -e
      uid=$(id -u rdptest)
      test "$(loginctl show-user rdptest -p Linger --value)" = yes
      runuser -u rdptest -- env XDG_RUNTIME_DIR="/run/user/$uid" \
        DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
        systemctl --user is-enabled yadm-sync.timer
      runuser -u rdptest -- env XDG_RUNTIME_DIR="/run/user/$uid" \
        DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
        systemctl --user is-active yadm-sync.timer
    '
}
check_sync_timer
docker exec "$name" systemctl is-enabled xrdp xrdp-sesman dotfiles-arch-maintenance.timer
docker exec "$name" systemctl is-active dotfiles-arch-maintenance.timer
# The container engine must not consume daemon RAM before a client uses it.
docker exec "$name" systemctl is-enabled docker.socket
docker exec "$name" systemctl is-active docker.socket
docker exec "$name" bash -c '! systemctl is-enabled --quiet docker.service && ! systemctl is-active --quiet docker.service'
docker exec "$name" runuser -u rdptest -- id -nG | grep -w docker
docker exec "$name" runuser -u rdptest -- docker compose version
docker exec "$name" runuser -u rdptest -- docker buildx version

# Verify the user can resolve URI handlers without needing a desktop login.
docker exec "$name" runuser -u rdptest -- env XDG_CURRENT_DESKTOP=OPENBOX bash -c '
  set -e
  command -v xdg-open
  for mime in x-scheme-handler/http x-scheme-handler/https text/html; do
    test "$(xdg-mime query default "$mime")" = google-chrome.desktop
  done
  handler=$(xdg-mime query default x-scheme-handler/vscode)
  [[ "$handler" =~ ^(com\.microsoft\.VSCode\.UrlHandler|code-url-handler)\.desktop$ ]]
  test -f "/usr/share/applications/$handler"
  grep -E "^Exec=.*--open-url" "/usr/share/applications/$handler"
  while IFS= read -r mime; do
    case "$mime" in
      x-scheme-handler/http|x-scheme-handler/https) ;;
      x-scheme-handler/*) test "$(xdg-mime query default "$mime")" = jagex-launcher.desktop ;;
    esac
  done < <(sed -n "s/^MimeType=//p" /usr/share/applications/jagex-launcher.desktop | tr ";" "\n")
'
docker exec "$name" bash -c '! pacman -Q qemu-guest-agent'
# Standard hosted CI has no supported GPU. Check the software fallback.
docker exec "$name" bash -c 'test -z "$(/usr/local/bin/dotfiles-rdp-render-device)" && pacman -Qq | grep -Fx xorgxrdp && ! pacman -Qq | grep -Fx xorgxrdp-glamor'
docker exec "$name" grep -F 'Option "DRI3" "0"' /etc/X11/xrdp/xorg.conf
docker exec "$name" grep -Fx "RestrictInboundClipboard=none" /etc/xrdp/sesman.ini
docker exec "$name" grep -Fx "RestrictOutboundClipboard=none" /etc/xrdp/sesman.ini
docker exec "$name" grep -Fx "cliprdr=true" /etc/xrdp/xrdp.ini
docker exec "$name" grep -Fx "rdpsnd=true" /etc/xrdp/xrdp.ini
docker exec "$name" systemctl is-active xrdp xrdp-sesman
docker exec "$name" pacman -Ql visual-studio-code-bin google-chrome jagex-launcher | grep -E "(/usr/share/applications/|/usr/bin/)"
docker exec "$name" bash -c '
  set -ex
  test "$(systemctl get-default)" = multi-user.target
  grep -A2 -Fx "[jckimble]" /etc/pacman.conf | grep -Fx "SigLevel = Required DatabaseRequired"
  pacman-conf --repo jckimble Server | grep -Fx "https://github.com/jckimble/pkgbuilds/releases/download/repository"
  ! pgrep -x Xorg && ! pgrep -x openbox && ! pgrep -x tint2
'

docker exec "$name" bash -c '
  set -ex
  panel=/home/rdptest/.config/tint2/tint2rc
  grep -Eq "^launcher_item_app = /usr/share/applications/(com.microsoft.VSCode|code)\.desktop$" "$panel"
  grep -Fx "launcher_item_app = /usr/share/applications/google-chrome.desktop" "$panel"
  grep -Fx "launcher_item_app = /usr/local/share/applications/dotfiles-jagex-launcher.desktop" "$panel"
  grep -F "<command>/usr/local/bin/dotfiles-jagex-launcher</command>" /home/rdptest/.config/openbox/menu.xml
  test -x /usr/local/bin/dotfiles-jagex-launcher
  command -v glxinfo
  while IFS= read -r desktop; do
    test -f "$desktop"
    grep -m1 "^Exec=" "$desktop"
    executable=$(sed -n "s/^Exec=//p" "$desktop" | head -n1 | cut -d" " -f1)
    test -n "$executable"
    command -v "$executable"
  done < <(sed -n "s/^launcher_item_app = //p" "$panel")
  command -v google-chrome-stable
  command -v xsetroot
  grep -Fx "panel_size = 100% 56" "$panel"
  grep -Fx "launcher_icon_size = 40" "$panel"
'

# Verify the production one-hour disconnect grace period, then shorten it
# only inside this disposable CI container to exercise real session teardown.
docker exec "$name" grep -Fx 'KillDisconnected=true' /etc/xrdp/sesman.ini
docker exec "$name" grep -Fx 'DisconnectedTimeLimit=3600' /etc/xrdp/sesman.ini
docker exec "$name" sed -i 's/^DisconnectedTimeLimit=3600$/DisconnectedTimeLimit=60/' /etc/xrdp/sesman.ini
docker exec "$name" systemctl restart xrdp-sesman xrdp
docker exec "$name" systemctl is-active xrdp-sesman xrdp

# Feed the RDP client a local disposable credential, not a production secret.
client=$(command -v xfreerdp3 || command -v xfreerdp)
setsid xvfb-run -a -s '-screen 0 1920x1080x24' bash -c 'printf "%s\n%s\n" "$DISPLAY" "$XAUTHORITY" > "$1"; shift; exec "$@"' bash "$client_env" "$client" \
    /v:127.0.0.1:13389 /u:rdptest "/p:$password" /size:1920x1080 \
    /cert:ignore /sec:tls /bpp:24 +clipboard /title:dotfiles-clipboard-ci /log-level:WARN &
client_pid=$!
for _ in {1..45}; do
    if docker exec "$name" pgrep -u rdptest -x tint2 >/dev/null 2>&1; then
        break
    fi
    sleep 2
done

docker exec "$name" pgrep -u rdptest -x openbox
docker exec "$name" pgrep -u rdptest -x tint2
for _ in {1..20}; do
    if docker exec "$name" pgrep -u rdptest -x pipewire-pulse >/dev/null; then break; fi
    sleep 1
done
docker exec "$name" pgrep -u rdptest -x pipewire
docker exec "$name" pgrep -u rdptest -x wireplumber
docker exec "$name" pgrep -u rdptest -x pipewire-pulse
docker exec "$name" test -x /usr/lib/pipewire-module-xrdp/load_pw_modules.sh
docker exec "$name" bash -c '
  set -e
  pid=$(pgrep -u rdptest -x openbox)
  runtime=$(tr "\\000" "\\n" < "/proc/$pid/environ" | sed -n "s/^PIPEWIRE_RUNTIME_DIR=//p")
  test -S "$runtime/pipewire-0"
  test -S "$runtime/pulse/native"
  runuser -u rdptest -- env PIPEWIRE_RUNTIME_DIR="$runtime" pw-cli info 0
  runuser -u rdptest -- env PIPEWIRE_RUNTIME_DIR="$runtime" pw-cli ls Node
'
# Exercise the real clipboard channel in both directions using X11 selections.
mapfile -t client_xenv < "$client_env"
client_window=$(env DISPLAY="${client_xenv[0]}" XAUTHORITY="${client_xenv[1]}" xdotool search --onlyvisible --name dotfiles-clipboard-ci | head -n1)
env DISPLAY="${client_xenv[0]}" XAUTHORITY="${client_xenv[1]}" xdotool windowfocus --sync "$client_window"
sleep 2
client_xclip() {
    timeout 10s env DISPLAY="${client_xenv[0]}" XAUTHORITY="${client_xenv[1]}" xclip -selection clipboard "$@"
}
guest_xclip() {
    docker exec -i "$name" bash -c '
      pid=$(pgrep -u rdptest -x openbox)
      display=$(tr "\000" "\n" < "/proc/$pid/environ" | sed -n "s/^DISPLAY=//p")
      auth=$(tr "\000" "\n" < "/proc/$pid/environ" | sed -n "s/^XAUTHORITY=//p")
      auth=${auth:-/home/rdptest/.Xauthority}
      if [[ "$1" == -i ]]; then
        timeout 10s runuser -u rdptest -- env DISPLAY="$display" XAUTHORITY="$auth" xclip -selection clipboard "$@" >/dev/null 2>&1
      else
        timeout 10s runuser -u rdptest -- env DISPLAY="$display" XAUTHORITY="$auth" xclip -selection clipboard "$@"
      fi
    ' bash "$@"
}
printf '%s' 'dotfiles-client-to-guest' | client_xclip -i
got=
for _ in {1..10}; do
    got=$(guest_xclip -o 2>/dev/null || true)
    [[ "$got" == 'dotfiles-client-to-guest' ]] && break
    sleep 1
done
printf 'Client to guest clipboard received: %q\n' "$got"
test "$got" = 'dotfiles-client-to-guest'
printf '%s' 'dotfiles-guest-to-client' | guest_xclip -i
got=
for _ in {1..10}; do
    got=$(client_xclip -o 2>/dev/null || true)
    [[ "$got" == 'dotfiles-guest-to-client' ]] && break
    sleep 1
done
printf 'Guest to client clipboard received: %q\n' "$got"
test "$got" = 'dotfiles-guest-to-client'
echo 'RDP clipboard transfer verified in both directions.'
# Maintenance must defer when a desktop session owns the lock.
docker exec "$name" systemctl start dotfiles-arch-maintenance.service
docker exec "$name" journalctl -u dotfiles-arch-maintenance.service --no-pager | grep "Desktop session active; defer upgrade"
# Use the actual DISPLAY/XAUTHORITY of the window manager. Open an xterm
# using the configured shortcut, then ensure it vanishes with the scope.
docker exec "$name" bash -c '
  set -e
  pid=$(pgrep -u rdptest -x openbox)
  display=$(tr "\000" "\n" < "/proc/$pid/environ" | sed -n "s/^DISPLAY=//p")
  auth=$(tr "\000" "\n" < "/proc/$pid/environ" | sed -n "s/^XAUTHORITY=//p")
  auth=${auth:-/home/rdptest/.Xauthority}
  runuser -u rdptest -- env DISPLAY="$display" XAUTHORITY="$auth" xrandr | grep "current 1920 x 1080"
  runuser -u rdptest -- env DISPLAY="$display" XAUTHORITY="$auth" xdotool key ctrl+alt+t
'
for _ in {1..10}; do
    if docker exec "$name" pgrep -u rdptest -x xterm; then
        break
    fi
    sleep 1
done
docker exec "$name" pgrep -u rdptest -x xterm
kill -- "-$client_pid"
wait "$client_pid" || true
client_pid=
# xrdp checks disconnected sessions periodically; allow scheduling slack.
for _ in {1..55}; do
    if docker exec "$name" bash -c '! pgrep -x Xorg && ! pgrep -u rdptest -x openbox && ! pgrep -u rdptest -x tint2 && ! pgrep -u rdptest -x xterm && ! pgrep -u rdptest -x pipewire && ! pgrep -u rdptest -x pipewire-pulse && ! pgrep -u rdptest -x wireplumber'; then
        break
    fi
    sleep 2
done
docker exec "$name" bash -c '! pgrep -x Xorg && ! pgrep -u rdptest -x openbox && ! pgrep -u rdptest -x tint2 && ! pgrep -u rdptest -x xterm && ! pgrep -u rdptest -x pipewire && ! pgrep -u rdptest -x pipewire-pulse && ! pgrep -u rdptest -x wireplumber'
docker exec "$name" systemctl is-active xrdp xrdp-sesman
check_sync_timer
# Simulate the Ansible facts of a KVM guest, without any local marker.
docker exec -i "$name" tee /home/rdptest/.config/ansible/ci-kvm.yml >/dev/null <<'YAML'
---
- name: Simulate KVM guest facts while preserving the other gathered facts
  hosts: localhost
  connection: local
  tasks:
    - name: Override only virtualization facts for the test
      ansible.builtin.set_fact:
        ansible_facts: "{{ ansible_facts | combine({'virtualization_type': 'kvm', 'virtualization_role': 'guest'}) }}"
- ansible.builtin.import_playbook: site.yml
YAML
docker exec "$name" runuser -u rdptest -- ansible-playbook /home/rdptest/.config/ansible/ci-kvm.yml -e dotfiles_arch_rdp=true
docker exec "$name" pacman -Q qemu-guest-agent
docker exec "$name" systemctl is-enabled qemu-guest-agent.service
echo 'RDP session and GUI/audio applications were torn down; listeners and sync timer remain available.'

# Exercise actual socket activation as the desktop user. Use nested-Docker-safe
# settings only in this disposable CI container, not in the installed profile.
docker exec "$name" mkdir -p /etc/docker
printf '%s\n' '{"storage-driver":"vfs","iptables":false,"ip6tables":false,"bridge":"none"}' | docker exec -i "$name" tee /etc/docker/daemon.json >/dev/null
docker exec "$name" timeout 60s runuser -u rdptest -- docker version
docker exec "$name" systemctl is-active docker.service
