#!/usr/bin/env bash
set -euo pipefail

# Use xdg-mime as the desktop user so other MIME associations are preserved.
register_handler() {
    local desktop=$1 mime=$2
    if [[ "$(xdg-mime query default "$mime")" != "$desktop" ]]; then
        xdg-mime default "$desktop" "$mime"
        echo "Updated URI handler: $mime -> $desktop"
    fi
    [[ "$(xdg-mime query default "$mime")" == "$desktop" ]]
}

chrome=google-chrome.desktop
test -f "/usr/share/applications/$chrome"
for mime in x-scheme-handler/http x-scheme-handler/https text/html; do
    register_handler "$chrome" "$mime"
done

# The URL-handler desktop entry uses --open-url, unlike the normal Code entry.
vscode=
for desktop in com.microsoft.VSCode.UrlHandler.desktop code-url-handler.desktop; do
    if [[ -f "/usr/share/applications/$desktop" ]]; then
        vscode=$desktop
        break
    fi
done
[[ -n "$vscode" ]] || { echo 'VS Code URL handler desktop entry missing' >&2; exit 1; }
register_handler "$vscode" x-scheme-handler/vscode

# Register only custom URI schemes advertised by the installed Jagex launcher.
# Never take ownership of ordinary web links from Chrome.
jagex=jagex-launcher.desktop
test -f "/usr/share/applications/$jagex"
while IFS= read -r mime; do
    case "$mime" in
        x-scheme-handler/http|x-scheme-handler/https) ;;
        x-scheme-handler/*) register_handler "$jagex" "$mime" ;;
    esac
done < <(sed -n 's/^MimeType=//p' "/usr/share/applications/$jagex" | tr ';' '\n')
