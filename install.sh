#!/bin/sh
# Install torch-tools for the current user, on macOS or on Windows inside WSL.
# Safe to re-run; it repairs a half-finished install.
# Usage: install.sh [netid] [slurm-account]   (the account is optional: torch-setup looks it up)
set -e
repo=$(cd "$(dirname "$0")" && pwd)
case $(uname -s) in MINGW*|MSYS*|CYGWIN*)
    echo "install.sh: on Windows, torch-tools runs inside WSL, not here; see 'Windows' in the README" >&2; exit 1 ;;
esac

# 0. Bring the tools up to date first, then start over with the new copy of this script.
if [ -z "$TORCH_TOOLS_PULLED" ] && [ -d "$repo/.git" ]; then
    git -C "$repo" pull -q --ff-only 2>/dev/null || echo "note: could not check for updates; installing the copy that is here"
    TORCH_TOOLS_PULLED=1 exec "$repo/install.sh" "$@"
fi
. "$repo/lib/local.sh"
if [ $os = wsl ]; then
    case $repo in /mnt/[a-z]/*)
        echo "install.sh: $repo is on a Windows drive; clone torch-tools into your Linux home instead (~/torch-tools)" >&2; exit 1 ;;
    esac
    winhome=$(windir USERPROFILE) && [ -d "$winhome" ] ||
        { echo "install.sh: cannot reach Windows from here; is Windows interop turned off in this WSL?" >&2; exit 1; }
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

include_torch() {  # include_torch <ssh config>: put "Include torch.conf" at its top, keeping a copy of the old file
    if grep -qs '^Include torch.conf' "$1"; then return; fi
    if grep -qs -E '^Host .*\btorch' "$1"; then
        echo "note: $1 already has Torch host entries; torch.conf now takes precedence, and the old ones can be deleted"
    fi
    if [ -e "$1" ]; then cp "$1" "$1.pre-torch-tools"; fi
    { echo "Include torch.conf"; echo; cat "$1" 2>/dev/null || true; } > "$1.new"
    mv "$1.new" "$1"
    echo "added 'Include torch.conf' to $1"
}

# 1. Commands: symlinks, so "git pull" updates them in place.
mkdir -p "$bindir"
for f in "$repo"/bin/*; do ln -sf "$f" "$bindir/"; done
# A command that has been renamed or removed leaves a link to nothing; clear those away.
for f in "$bindir"/torch-*; do
    if [ -L "$f" ] && [ ! -e "$f" ]; then
        case $(readlink "$f") in "$repo"/bin/*) rm -f "$f" ;; esac
    fi
done
echo "linked commands into $bindir"

# 2. Per-user settings. Without an account here, torch-setup looks it up after the first sign-in.
if [ -n "$2" ] && ! grep -Eqsx 'TORCH_ACCOUNT=[A-Za-z0-9_]+' "$conf"; then
    ask "Slurm account (e.g. torch_pr_123_general)" '[A-Za-z0-9_]+' "$2"
    mkdir -p "$(dirname "$conf")"
    cat > "$conf" <<END
# Settings for torch-tools.
TORCH_ACCOUNT=$answer
# Default resources for torch-tools-dev; arguments to torch-job-start / torch-code override these.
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
include_torch "$sshmain" && chmod 600 "$sshmain"

# 4. PATH: make sure a new shell finds the commands, then (at the end) give this window one.
needshell= pathnote=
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
        # A startup file that cannot be written (often one left owned by root after a sudo) must
        # not end the install: say how to repair it, and go on to set up everything else.
        if { printf '\n# Added by torch-tools\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$rc"; } 2>/dev/null; then
            echo "added ~/.local/bin to PATH in $rc"
        else
            needshell=
            pathnote="could not write to $rc, so the torch commands will not be found by name yet.
  To fix it, run these two lines (the first asks for your password):
      sudo chown $(id -un) \"$rc\"
      $repo/install.sh
  Until then, a command works by its full path: $repo/bin/torch-code"
            echo "note: could not write to $rc; continuing with the rest (see the end)"
        fi
    fi ;;
esac

# 5. expect drives the sign-in (torch-up). macOS comes with it; Ubuntu does not.
if ! command -v expect >/dev/null; then
    if command -v apt-get >/dev/null; then
        echo "installing 'expect', which runs the sign-in; this may ask for your Ubuntu password"
        sudo sh -c 'apt-get update -qq && apt-get install -y -qq expect' >/dev/null ||
            echo "note: could not install expect; run: sudo apt-get update && sudo apt-get install expect"
    else
        echo "note: install 'expect' with your package manager; the sign-in needs it"
    fi
fi

# 6. SSH key for the hop to compute nodes (torch-setup registers it on Torch).
if ! ls "$HOME"/.ssh/id_*.pub >/dev/null 2>&1; then
    echo "creating an SSH key; choose a passphrase, or press ENTER twice for none"
    if ssh-keygen -q -t ed25519 -f "$HOME/.ssh/id_ed25519"; then
        # Hand the key to the agent, where there is one (WSL starts none).
        ssh-add --apple-use-keychain "$HOME/.ssh/id_ed25519" 2>/dev/null ||
            { [ -z "$SSH_AUTH_SOCK" ] || ssh-add "$HOME/.ssh/id_ed25519" || true; }
    else
        echo "note: no SSH key was created; re-run install.sh to try again"
    fi
fi

# 7. Windows: VS Code there connects with Windows' own ssh, which reads Windows' own ~/.ssh.
#    Give it an entry for torch-job that tunnels through WSL, and a copy of the key.
if [ $os = wsl ]; then
    winssh=$winhome/.ssh
    mkdir -p "$winssh"
    netid=$(ssh -G torch 2>/dev/null | awk '$1 == "user" { print $2; exit }')
    sed -e "s/NETID/$netid/" -e "s/DISTRO/$WSL_DISTRO_NAME/" -e "s/LINUXUSER/$(id -un)/" \
        -e "s|PROXY|$bindir/torch-job-proxy|" "$repo/ssh/torch-windows.conf.template" > "$winssh/torch.conf"
    echo "wrote $winssh/torch.conf"
    include_torch "$winssh/config"
    key=$HOME/.ssh/id_ed25519
    [ -r "$key" ] || { key=$(ls "$HOME"/.ssh/id_*.pub 2>/dev/null | head -1); key=${key%.pub}; }
    if [ -r "$key" ] && ! cmp -s "$key" "$winssh/torch-tools-key"; then
        cp "$key" "$winssh/torch-tools-key"
        echo "copied the SSH key to $winssh/torch-tools-key"
    fi
fi

# 8. VS Code: the 'code' command, the Remote - SSH extension, and three settings.
find_code || true
if [ -z "$code" ]; then
    echo "note: VS Code not found; install it from https://code.visualstudio.com and re-run install.sh"
else
    [ $os = wsl ] || command -v code >/dev/null || { ln -sf "$code" "$bindir/code"; echo "linked VS Code's 'code' command into $bindir"; }
    if ! run_code --list-extensions 2>/dev/null | tr -d '\r' | grep -qix 'ms-vscode-remote.remote-ssh'; then
        run_code --install-extension ms-vscode-remote.remote-ssh >/dev/null 2>&1 &&
            echo "installed the Remote - SSH extension" ||
            echo "note: could not install the Remote - SSH extension; install it from the Extensions panel"
    fi
    vsset=$(vscode_settings)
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
if [ -n "$pathnote" ]; then
    printf '\nNOT FINISHED: %s\n' "$pathnote"
else
    echo "done. Next: torch-code   (torch-doctor shows what, if anything, is still missing)"
fi

# 9. This window was opened before the PATH change, so hand it a fresh shell that has it.
if [ -n "$needshell" ]; then
    if [ -t 0 ] && [ -t 1 ]; then
        echo "starting a fresh shell in this window so the torch commands are found"
        exec "$SHELL" -l
    fi
    echo "open a new terminal window before running torch-code"
fi
