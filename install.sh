#!/bin/sh
# Install torch-tools for the current user. Safe to re-run; it repairs a half-finished install.
# Usage: install.sh [netid] [slurm-account]
set -e
repo=$(cd "$(dirname "$0")" && pwd)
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

# 2. Per-user settings.
if ! grep -Eqsx 'TORCH_ACCOUNT=[A-Za-z0-9_]+' "$conf"; then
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

# 4. Checks.
case ":$PATH:" in *":$bindir:"*) ;; *)
    case ${SHELL##*/} in
        zsh)  rc=$HOME/.zshrc ;;
        bash) rc=$HOME/.bash_profile   # bash reads only the first of these that exists
              for f in .bash_profile .bash_login .profile; do [ -e "$HOME/$f" ] && { rc=$HOME/$f; break; }; done ;;
        *)    rc= ;;
    esac
    if [ -z "$rc" ]; then
        echo "note: add $bindir to your PATH"
    elif grep -qsF '.local/bin' "$rc"; then
        echo "note: $rc already puts ~/.local/bin on PATH; open a new terminal window"
    else
        printf '\n# Added by torch-tools\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$rc"
        echo "added ~/.local/bin to PATH in $rc; open a new terminal window (or run: source $rc)"
    fi ;;
esac
command -v code >/dev/null || echo "note: VS Code's 'code' command is not on PATH (Command Palette: Shell Command: Install 'code' command in PATH)"
ls "$HOME"/.ssh/id_*.pub >/dev/null 2>&1 || echo "note: no SSH key found; see 'SSH key' in the README"
echo "done. Next: torch-dev"
