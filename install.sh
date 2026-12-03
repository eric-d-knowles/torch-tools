#!/bin/sh
# Install torch-tools for the current user. Safe to re-run.
# Usage: install.sh [netid] [slurm-account]
set -e
repo=$(cd "$(dirname "$0")" && pwd)
bindir=$HOME/.local/bin
conf=${XDG_CONFIG_HOME:-$HOME/.config}/torch/config
sshconf=$HOME/.ssh/torch.conf
sshmain=$HOME/.ssh/config

# 1. Commands: symlinks, so "git pull" updates them in place.
mkdir -p "$bindir"
for f in "$repo"/bin/*; do ln -sf "$f" "$bindir/"; done
echo "linked commands into $bindir"

# 2. Per-user settings.
if [ ! -e "$conf" ]; then
    account=$2
    [ -n "$account" ] || { printf "Slurm account (e.g. torch_pr_123_general): "; read -r account; }
    mkdir -p "$(dirname "$conf")"
    cat > "$conf" <<END
# Settings for torch-tools.
TORCH_ACCOUNT=$account
# Default resources for devjob; arguments to torch-job-start / torch-dev override these.
TORCH_SBATCH_DEFAULTS="--time=8:00:00 --cpus-per-task=16 --mem=64G"
END
    echo "wrote $conf"
fi

# 3. SSH hosts, kept in their own file and included from ~/.ssh/config.
mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
if [ ! -e "$sshconf" ]; then
    netid=$1
    [ -n "$netid" ] || { printf "NYU NetID: "; read -r netid; }
    sed "s/NETID/$netid/" "$repo/ssh/torch.conf.template" > "$sshconf"
    chmod 600 "$sshconf"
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
case ":$PATH:" in *":$bindir:"*) ;; *) echo "note: add $bindir to your PATH (e.g. in ~/.zshrc: export PATH=\"\$HOME/.local/bin:\$PATH\")" ;; esac
command -v code >/dev/null || echo "note: VS Code's 'code' command is not on PATH (Command Palette: Shell Command: Install 'code' command in PATH)"
ls "$HOME"/.ssh/id_*.pub >/dev/null 2>&1 || echo "note: no SSH key found; see 'SSH key' in the README"
echo "done. Next: torch-dev"
