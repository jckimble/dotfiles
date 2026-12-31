#!/usr/bin/env bash
# Native Codespaces/devcontainer installer. User-only, no sudo, apt or systemd.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
state="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/container-backups"
for file in .zshrc .tmux.conf .vimrc .config/vimplug .config/powerline-double-cyan.tmuxtheme; do
    src="$root/$file"
    dest="$HOME/$file"
    [[ "$src" -ef "$dest" ]] && continue
    if [[ -e "$dest" || -L "$dest" ]]; then
        cmp -s "$src" "$dest" && continue
        backup="$state/$file"
        if [[ ! -e "$backup" && ! -L "$backup" ]]; then
            mkdir -p "$(dirname "$backup")"
            cp -a -- "$dest" "$backup"
        fi
        if [[ -d "$dest" && ! -L "$dest" ]]; then
            echo "Not replacing existing directory $dest" >&2
            continue
        fi
        rm -f -- "$dest"
    fi
    mkdir -p "$(dirname "$dest")"
    cp -- "$src" "$dest"
done

# Retain Codespaces-provided credentials, integration and user identity.
if command -v git >/dev/null; then
    for key in push.default push.followTags push.autoSetupRemote branch.autosetuprebase color.ui tag.forceSignAnnotated init.defaultBranch; do
        value=$(git config --file "$root/.gitconfig" --get "$key")
        git config --global "$key" "$value"
    done
    for key in user.name user.email; do
        if ! git config --global --get "$key" >/dev/null; then
            git config --global "$key" "$(git config --file "$root/.gitconfig" --get "$key")"
        fi
    done
fi
# Project devcontainers own their packages; gracefully handle minimalist images.
for tool in zsh tmux vim; do
    command -v "$tool" >/dev/null || echo "Optional tool $tool is not installed in this image."
done
if command -v vim >/dev/null && command -v curl >/dev/null; then
    if ! vim -T dumb -n -i NONE -es -u NONE -S "$HOME/.config/vimplug" '+PlugInstall --sync' +qall; then
        echo 'Vim plugin installation was incomplete; retry :PlugInstall when online.' >&2
    fi
fi
echo 'Installed lightweight container dotfiles.'
