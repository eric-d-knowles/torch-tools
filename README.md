# torch-tools

Small macOS helpers for working on NYU's Torch cluster from local VS Code.
Sign in once with the Microsoft PIN, hold a compute node with a Slurm job, and
point VS Code at that node under a fixed host name.

| Command | What it does |
|---|---|
| `torch-dev [/remote/folder] [sbatch options]` | The whole chain: sign in if needed, start `devjob` if needed, open VS Code on its node. |
| `torch-up` | Open the shared SSH connection. Copies the PIN to the clipboard and opens the sign-in page. |
| `torch-check` / `torch-down` | Report on / close the shared connection. |
| `torch-job-start [sbatch options]` | Submit `devjob` (unless one is queued or running) and wait until it runs. |
| `torch-job-stop` | Cancel `devjob`. Other jobs are not touched. |
| `torch-job-proxy` | Used by SSH for `Host torch-job`; not run by hand. |

## Install

```sh
git clone https://github.com/eric-d-knowles/torch-tools ~/torch-tools
~/torch-tools/install.sh <netid> <slurm-account>
```

Run these two lines on their own, before anything further down this page. With
the NetID and account left off, the installer asks for them; it then:

- symlinks the commands into `~/.local/bin` (so `git pull` updates them),
- puts `~/.local/bin` on your PATH if it is not there (one line added to
  `~/.zshrc` or `~/.bash_profile`; open a new terminal window afterwards),
- writes `~/.config/torch/config` (account and default job resources),
- writes `~/.ssh/torch.conf` and adds `Include torch.conf` to `~/.ssh/config`
  (the previous config is saved as `~/.ssh/config.pre-torch-tools`).

It is safe to re-run: it keeps the two files it wrote, and redoes them only if
they are incomplete.

## One-time setup

**SSH key.** The login node uses the Microsoft PIN, but the hop to a compute
node uses a key. Create one if you have none, and register it on Torch. Run
these one line at a time (each asks for input), and copy them from this page
rather than from a chat or email, which can change the quote marks:

```sh
ssh-keygen -t ed25519
ssh-add --apple-use-keychain ~/.ssh/id_ed25519
ssh torch 'mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys' < ~/.ssh/id_ed25519.pub
```

**VS Code.** Install the *Remote - SSH* extension and the `code` shell command
(Command Palette → "Shell Command: Install 'code' command in PATH"), and add
to `settings.json`:

```json
"remote.SSH.connectTimeout": 120,
"remote.SSH.lockfilesInTmp": true,
"remote.SSH.useFlock": false
```

**VS Code server on scratch.** Keeps it out of your home quota. On Torch:

```sh
mkdir -p /scratch/$USER/.vscode-server && ln -s /scratch/$USER/.vscode-server ~/.vscode-server
```

## Daily use

```sh
torch-dev /scratch/$USER/myproject     # start of the day
torch-job-stop                         # when you are done
```

`devjob` is a placeholder job (`sleep infinity`) that holds the node until its
time limit. Change the defaults in `~/.config/torch/config`, or override them
per run: `torch-dev --time=4:00:00 --gres=gpu:1`. Options are ignored when an
existing `devjob` is reused; run `torch-job-stop` first to get a different
allocation.

## Notes

- If a sign-in is started and abandoned, the login node may refuse connections
  from your address for a few minutes ("Not allowed at this time"). Wait and retry.
- The SSH entries turn off host key checking and forward your SSH agent, as in
  the configuration they were derived from. Remove `ForwardAgent yes` from
  `~/.ssh/torch.conf` if you do not use your local keys from the cluster.
- Update with `git -C ~/torch-tools pull`.
