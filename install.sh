#!/bin/sh
# Install torch-tools for the current user. Safe to re-run; it repairs a half-finished install.
# Usage: install.sh [netid] [slurm-account]   (the account is optional: torch-setup looks it up)
set -e
repo=$(cd "$(dirname "$0")" && pwd)

# 0. Bring the tools up to date first, then start over with the new copy of this script.
if [ -z "$TORCH_TOOLS_PULLED" ] && [ -d "$repo/.git" ]; then
    git -C "$repo" pull -q --ff-only 2>/dev/null || echo "note: could not check for updates; installing the copy that is here"
    TORCH_TOOLS_PULLED=1 exec "$repo/install.sh" "$@"
fi
bindir=$HOME/.local/bin
conf=${XDG_CONFIG_HOME:-$HOME/.config}/torch/config
sshconf=$HOME/.ssh/torch.conf
sshmain=$HOME/.ssh/config

ask() {  # ask <prompt> <pattern> <initial value>; the checked answer is left in $answer
    answer=$3
    until printf '%s\n' "$answer" | grep -Eqx "$2"; do
        [ -z "$answer" ] || echo "  '$answer' does not look right; type just the value and press ENTER" >&2
        printf '%s: ' "$1"; read -r answer || exit 1
    done
}

# 1. Commands: symlinks, so "git pull" updates them in place.
mkdir -p "$bindir"
for f in "$repo"/bin/*; do ln -sf "$f" "$bindir/"; done
echo "linked commands into $bindir"

# 2. Per-user settings. Without an account here, torch-setup looks it up after the first sign-in.
if [ -n "$2" ] && ! grep -Eqsx 'TORCH_ACCOUNT=[A-Za-z0-9_]+' "$conf"; then
    ask "Slurm account (e.g. torch_pr_123_general)" '[A-Za-z0-9_]+' "$2"
    mkdir -p "$(dirname "$conf")"
    cat > "$conf" <<END
# Settings for torch-tools.
TORCH_ACCOUNT=$answer
# Default resources for devjob; arguments to torch-job-start / torch-dev override these.
TORCH_SBATCH_DEFAULTS="--time=8:00:00 --cpus-per-task=16 --mem=64G"
END
    echo "wrote $conf"
fi

# 3. SSH hosts, kept in their own file and included from ~/.ssh/config.
mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
if ! grep -qs '^Host torch-job' "$sshconf"; then
    ask "NYU NetID (e.g. abc123)" '[a-z0-9]+' "$1"
    sed "s/NETID/$answer/" "$repo/ssh/torch.conf.template" > "$sshconf.new"
    mv "$sshconf.new" "$sshconf" && chmod 600 "$sshconf"
    echo "wrote $sshconf"
fi
if ! grep -qs '^Include torch.conf' "$sshmain"; then
    if grep -qs -E '^Host .*\btorch' "$sshmain"; then
        echo "note: $sshmain already has Torch host entries; torch.conf now takes precedence, and the old ones can be deleted"
    fi
    [ -e "$sshmain" ] && cp "$sshmain" "$sshmain.pre-torch-tools"
    { echo "Include torch.conf"; echo; cat "$sshmain" 2>/dev/null || true; } > "$sshmain.new"
    mv "$sshmain.new" "$sshmain" && chmod 600 "$sshmain"
    echo "added 'Include torch.conf' to $sshmain"
fi

# 4. PATH: make sure a new shell finds the commands, then (at the end) give this window one.
needshell=
onpath() { "$SHELL" -lic 'case ":$PATH:" in *":$HOME/.local/bin:"*) exit 0 ;; esac; exit 1' </dev/null >/dev/null 2>&1; }
case ":$PATH:" in *":$bindir:"*) ;; *)
    needshell=1
    case ${SHELL##*/} in
        zsh)  rc=$HOME/.zshrc ;;
        bash) rc=$HOME/.bash_profile   # bash reads only the first of these that exists
              for f in .bash_profile .bash_login .profile; do [ -e "$HOME/$f" ] && { rc=$HOME/$f; break; }; done ;;
        *)    rc= ;;
    esac
    if [ -z "$rc" ]; then
        needshell=; echo "note: add $bindir to your PATH"
    elif ! onpath; then
        printf '\n# Added by torch-tools\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$rc"
        echo "added ~/.local/bin to PATH in $rc"
    fi ;;
esac

# 5. SSH key for the hop to compute nodes (torch-setup registers it on Torch).
if ! ls "$HOME"/.ssh/id_*.pub >/dev/null 2>&1; then
    echo "creating an SSH key; choose a passphrase, or press ENTER twice for none"
    if ssh-keygen -q -t ed25519 -f "$HOME/.ssh/id_ed25519"; then
        ssh-add --apple-use-keychain "$HOME/.ssh/id_ed25519" 2>/dev/null || ssh-add "$HOME/.ssh/id_ed25519" || true
    else
        echo "note: no SSH key was created; re-run install.sh to try again"
    fi
fi

# 6. VS Code: the 'code' command, the Remote - SSH extension, and three settings.
code=$(command -v code) || for code in \
    "/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code" \
    "$HOME/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code" ""; do
    [ -x "$code" ] && break
done
if [ -z "$code" ]; then
    echo "note: VS Code not found; install it from https://code.visualstudio.com and re-run install.sh"
else
    command -v code >/dev/null || { ln -sf "$code" "$bindir/code"; echo "linked VS Code's 'code' command into $bindir"; }
    if ! "$code" --list-extensions 2>/dev/null | grep -qix 'ms-vscode-remote.remote-ssh'; then
        "$code" --install-extension ms-vscode-remote.remote-ssh >/dev/null 2>&1 &&
            echo "installed the Remote - SSH extension" ||
            echo "note: could not install the Remote - SSH extension; install it from the Extensions panel"
    fi
    vsset="$HOME/Library/Application Support/Code/User/settings.json"
    missing=
    for k in remote.SSH.connectTimeout remote.SSH.lockfilesInTmp remote.SSH.useFlock; do
        grep -qsF "\"$k\"" "$vsset" || missing="$missing $k"
    done
    if [ -n "$missing" ]; then
        # Only an absent or empty settings file is written; one with content is yours to edit.
        case $(tr -d ' \t\r\n' 2>/dev/null < "$vsset") in
            ""|"{}")
                mkdir -p "$(dirname "$vsset")"
                cat > "$vsset" <<END
{
    "remote.SSH.connectTimeout": 120,
    "remote.SSH.lockfilesInTmp": true,
    "remote.SSH.useFlock": false
}
END
                echo "wrote VS Code settings to $vsset" ;;
            *)  echo "note: add the settings under 'VS Code settings' in the README to settings.json (missing:$missing)" ;;
        esac
    fi
fi
echo "done. Next: torch-dev   (torch-doctor shows what, if anything, is still missing)"

# 7. This window was opened before the PATH change, so hand it a fresh shell that has it.
if [ -n "$needshell" ]; then
    if [ -t 0 ] && [ -t 1 ]; then
        echo "starting a fresh shell in this window so the torch commands are found"
        exec "$SHELL" -l
    fi
    echo "open a new terminal window before running torch-dev"
fi
