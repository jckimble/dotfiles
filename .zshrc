# Lines configured by zsh-newuser-install
HISTFILE=~/.histfile
HISTSIZE=1000
SAVEHIST=1000
setopt autocd
bindkey -v
# End of lines configured by zsh-newuser-install
# The following lines were added by compinstall
zstyle :compinstall filename '~/.zshrc'

autoload -Uz compinit
compinit
# End of lines added by compinstall
PROMPT='%(?.%F{green}.%F{red})%#%f '
RPROMPT='%B%F{cyan}%1~%f%b'
setopt HIST_IGNORE_DUPS
setopt HIST_FIND_NO_DUPS
setopt HIST_REDUCE_BLANKS

setopt CORRECT

alias ls='ls --color=auto'

function retry(){
	if ! "$@"; then
		sleep 1
		echo "Retrying $@"
		retry "$@"
	fi
}

function funny(){
	fortune -o | cowthink | lolcat -p 1
}

export TERM=screen-256color
export EDITOR=vim

# RDP is X11 and does not require the Wayland/VM sandbox workarounds.
if [[ "${DOTFILES_RDP_SESSION:-}" == 1 ]]; then
    export CHROMIUM_FLAGS="--ozone-platform=x11"
    export ELECTRON_OZONE_PLATFORM_HINT=x11
else
    export CHROMIUM_FLAGS="--no-sandbox --ozone-platform=wayland --enable-features=WebUIDarkMode --force-dark-mode"
    export ELECTRON_OZONE_PLATFORM_HINT=wayland
fi


if [ -d "$HOME/.local/bin" ]; then
	PATH="$HOME/.local/bin:$PATH"
fi

if [ -f "$HOME/.env" ]; then
	. $HOME/.env
fi

if [ "${BUILD_DATE}" != "unknown" ] && [ "${BUILD_DATE}" != "" ]; then
	echo "Container Built ${BUILD_DATE} At ${BUILD_TIME}"
fi

case $- in *i*)
  if [ -z "$TMUX" ] && [ "${DOTFILES_RDP_SESSION:-}" != 1 ]; then exec tmux; fi;;
esac
