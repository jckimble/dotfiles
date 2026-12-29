#!/usr/bin/env bash
set -euo pipefail

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fixture="$tmp/fixture"
git init -q -b master "$fixture"
git -C "$fixture" config user.name "CI"
git -C "$fixture" config user.email "ci@example.invalid"
mkdir -p "$fixture/.config/yadm/hooks"
cp .config/yadm/hide-readme "$fixture/.config/yadm/"
cp .config/yadm/hooks/post_clone .config/yadm/hooks/post_pull "$fixture/.config/yadm/hooks/"
cp .config/weston.ini "$fixture/.config/"
printf 'Tracked repository README\n' > "$fixture/README.md"
git -C "$fixture" add .
git -C "$fixture" commit -qm 'test: initial fixture'

run_yadm() {
    local home=$1
    shift
    HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share" yadm "$@"
}

home="$tmp/home"
mkdir "$home"
run_yadm "$home" clone --no-bootstrap "$fixture"
test ! -e "$home/README.md"
(cd "$home" && run_yadm "$home" ls-files -v -- README.md | grep -Fx 'S README.md')

# Upstream can change README.md; it should remain hidden after a pull.
printf 'Updated tracked repository README\n' > "$fixture/README.md"
git -C "$fixture" commit -qam 'test: update README'
(cd "$home" && run_yadm "$home" pull --ff-only)
test ! -e "$home/README.md"
(cd "$home" && run_yadm "$home" ls-files -v -- README.md | grep -Fx 'S README.md')

# A pre-existing home README must never be deleted.
personal="$tmp/personal"
mkdir "$personal"
printf 'Personal notes\n' > "$personal/README.md"
run_yadm "$personal" clone --no-bootstrap "$fixture"
grep -Fx 'Personal notes' "$personal/README.md"
echo 'README clone/pull and personal-file preservation verified.'
