# torch-tools

Small helpers for working on NYU's Torch cluster from local VS Code, on macOS
or Windows. Sign in once with the Microsoft PIN, hold a compute node with a
Slurm job, and point VS Code at that node under a fixed host name.

## Get started

You need [VS Code](https://code.visualstudio.com) installed, your NYU NetID,
and membership in an HPC project: Torch runs jobs only for project members.
Your PI adds you at <https://projects.hpc.nyu.edu>. Without it you can sign in
and reach the login node (`torch-shell --login`), but not a compute node.

### macOS

In Terminal:

```sh
git clone https://github.com/eric-d-knowles/torch-tools ~/torch-tools
~/torch-tools/install.sh <netid>
```

Then, in the same window:

```sh
torch-code myproject
```

On a Mac that has never used `git`, the first line offers to install Apple's
command line tools; accept, wait for it to finish, and run the line again.

### Windows

On Windows the tools run inside WSL, the Linux environment that comes with
Windows 10 and 11. VS Code itself stays an ordinary Windows program; install
it with the normal Windows installer, not inside WSL.

1. If you do not have WSL yet: right-click the Start button, choose
   *Terminal (Admin)*, and run

   ```
   wsl --install
   ```

   Restart when it asks. After the restart an *Ubuntu* window opens and has
   you choose a Linux user name and password; they are separate from your
   Windows and NYU ones.

2. In the Ubuntu window (find it later as *Ubuntu* in the Start menu):

   ```sh
   git clone https://github.com/eric-d-knowles/torch-tools ~/torch-tools
   ~/torch-tools/install.sh <netid>
   ```

   The installer asks for the Linux password once, to install the `expect`
   package.

3. Then, in the same window:

   ```sh
   torch-code myproject
   ```

Every `torch-` command is typed in the Ubuntu window, not in PowerShell or
Command Prompt. Keep that window open while you work: Windows may shut WSL
down when its last window closes, and the sign-in goes with it. If VS Code
then loses its connection, open Ubuntu and run `torch-code` again.

**Why WSL.** The tools hold one signed-in SSH connection open and send
everything through it, so the PIN is needed once and not for every window VS
Code opens. Windows' own `ssh` cannot share a connection that way; the one in
WSL can. Ubuntu is the distribution `wsl --install` gives you, and the one the
installer can add `expect` to by itself. Another distribution works if you
install `git`, `ssh` and `expect` in it yourself. Clone the tools into the
Linux home as shown, not onto a Windows drive (`/mnt/c/...`).

### Either way

`torch-code myproject` opens VS Code on a compute node, in
`/scratch/<netid>/myproject`. The first run also signs you in (paste the PIN
in the browser, then press ENTER in the terminal) and finishes the setup on
the Torch side. When you are done for the day, `torch-job-stop`.

If anything does not work, run `torch-doctor`: it checks each piece and says
how to fix what is missing.

## Commands

| Command | What it does |
|---|---|
| `torch-code [folder] [sbatch options]` | The whole chain: sign in if needed, start `torch-tools-dev` if needed, open VS Code on its node. |
| `torch-shell [sbatch options] [command]` | The same chain, ending in a terminal on the node instead of VS Code. `torch-shell --login` goes to the login node. |
| `torch-venv [--python] [--r] <folder>` | Set up a project folder for Python, R, or both, each registered as a Jupyter kernel. |
| `torch-doctor` | Check the setup on this computer and on Torch, and say how to fix what is missing. |
| `torch-up` | Open the shared SSH connection. Copies the PIN to the clipboard and opens the sign-in page. |
| `torch-check` / `torch-down` | Report on / close the shared connection. |
| `torch-job-start [sbatch options]` | Submit `torch-tools-dev` (unless one is queued or running) and wait until it runs. |
| `torch-job-stop` | Cancel `torch-tools-dev`. Other jobs are not touched. |
| `torch-update` | Fetch the current version of these tools and re-run the installer. |
| `torch-setup` | The Torch side of the setup. `torch-code` runs it the first time; safe to re-run. Run it again to change the Slurm account. |
| `torch-job-proxy` | Used by SSH for `Host torch-job`; not run by hand. |

A folder that does not start with `/` is taken to be under `/scratch/<netid>`,
so `torch-code myproject` and `torch-code /scratch/<netid>/myproject` are the
same. Do not write `/scratch/$USER/...` on your own computer: `$USER` there is
your Mac or Linux login, which is usually not your NetID.

## Daily use

```sh
torch-code myproject      # start of the day
torch-job-stop           # when you are done
```

`torch-tools-dev` is a placeholder job (`sleep infinity`) that holds the node until its
time limit. Change the defaults in `~/.config/torch/config`, or override them
per run: `torch-code myproject --time=4:00:00 --gres=gpu:1`. Options are ignored
when an existing `torch-tools-dev` is reused; run `torch-job-stop` first to get a
different allocation.

**The Slurm account.** The job is charged to the account saved in
`~/.config/torch/config`. If you are in more than one project and want a
different one, run `torch-setup`: it lists your accounts and asks which to use
(ENTER keeps the current one). A job that is already queued or running stays
on the old account; `torch-job-stop`, then `torch-code`, starts one on the new.

To change it by hand instead, edit the file on your own computer (not on
Torch):

```sh
open -e ~/.config/torch/config     # macOS
nano ~/.config/torch/config        # Windows (Ubuntu), or macOS
```

and put the account after the `=` on the `TORCH_ACCOUNT` line, with no spaces
or quotes:

```sh
TORCH_ACCOUNT=torch_pr_123_general
```

## A terminal on the node

```sh
torch-shell                    # a shell on the torch-tools-dev node
torch-shell nvidia-smi         # run one command there
torch-shell --login            # a shell on the login node
```

Like `torch-code`, `torch-shell` signs in and starts `torch-tools-dev` first if it has to,
and takes the same sbatch options: `torch-shell --gres=gpu:1`. Write them as
`--name=value`; the first argument that does not start with `-` begins the
command to run. `--login` needs no job.

Underneath, these are `ssh torch-job` and `ssh torch`, which also work by
themselves once you are signed in and the job is running, as does `ssh <node>`
for a compute node by name.

## Python, R and Jupyter

```sh
torch-venv myproject                # Python
torch-venv --r myproject            # R
torch-venv --python --r myproject   # both
```

Each language gets its own Jupyter kernel, "Python (myproject)" or
"R (myproject)"; pick it in a notebook. Running `torch-venv` again is safe: it
keeps what is there and adds what is missing.

**Python.** `torch-venv` creates `/scratch/<netid>/myproject/.venv`. The
environment is built on Torch's `anaconda3` module and can import everything
that comes with it (numpy, pandas, and so on). To add a package, in a terminal
on Torch:

```sh
/scratch/$USER/myproject/.venv/bin/python -m pip install <package>
```

If the folder has a `requirements.txt`, `torch-venv` installs it. Files on
scratch that go unused are eventually deleted, so keep a `requirements.txt`;
running `torch-venv myproject` again rebuilds the environment from it.

**R.** `torch-venv --r` creates a package library,
`/scratch/<netid>/myproject/.Rlib/<R version>`, on top of the packages that
come with Torch's `r` module (the tidyverse, for one). To add a
package, in a notebook that uses the kernel:

```r
install.packages("<package>")
```

It goes into the project's library, not your home folder. There is no
counterpart to `requirements.txt` for R: if scratch is cleared, install the
packages again. When Torch gets a newer R, `torch-venv --r myproject` moves the
kernel to it and starts a new library for that version.

## What the setup does

`install.sh`, on your computer (safe to re-run; it keeps what is already there):

- fetches the current version of the tools, and symlinks the commands into
  `~/.local/bin`,
- puts `~/.local/bin` on your PATH if it is not there (one line added to
  `~/.zshrc` or `~/.bash_profile`; Ubuntu already has it), and restarts the
  shell in that window so the commands are found straight away,
- writes `~/.ssh/torch.conf` and adds `Include torch.conf` to `~/.ssh/config`
  (the previous config is saved as `~/.ssh/config.pre-torch-tools`),
- creates an SSH key if you have none (the login node uses the Microsoft PIN,
  but the hop to a compute node uses a key),
- links VS Code's `code` command into `~/.local/bin` if it is not on your
  PATH (macOS only), installs the *Remote - SSH* extension, and writes the VS
  Code settings below if your `settings.json` is absent or empty.

On Windows, where all of the above happens inside WSL, it also

- installs `expect` with `apt-get`, if it is missing,
- writes `torch.conf` in the Windows `.ssh` folder (`C:\Users\<you>\.ssh`) and
  adds `Include torch.conf` to the `config` there, saving the previous one as
  `config.pre-torch-tools`. VS Code uses Windows' `ssh`, which reads that
  folder; the one entry, `torch-job`, passes the connection to WSL,
- copies your SSH key from WSL to `torch-tools-key` in the same folder, since
  Windows' `ssh` is what logs in to the compute node.

`torch-setup`, on Torch (run by `torch-code` the first time):

- looks up your Slurm account and saves it in `~/.config/torch/config`; it
  asks only if you have more than one, or none can be found. Run by hand
  later, it offers the choice again,
- adds your SSH key to `~/.ssh/authorized_keys`, unless it is already there,
- links `~/.vscode-server` to `/scratch/<netid>/.vscode-server`, to keep the
  VS Code server out of your home quota.

**VS Code settings.** If you already had a `settings.json` with content, the
installer leaves it alone; add these yourself (Command Palette → "Preferences:
Open User Settings (JSON)"):

```json
"remote.SSH.connectTimeout": 120,
"remote.SSH.lockfilesInTmp": true,
"remote.SSH.useFlock": false
```

## Notes

- If a sign-in is started and abandoned, the login node may refuse connections
  from your address for a few minutes ("Not allowed at this time"). Wait and retry.
- The SSH entries turn off host key checking and forward your SSH agent, as in
  the configuration they were derived from. Remove `ForwardAgent yes` from
  `~/.ssh/torch.conf` if you do not use your local keys from the cluster.
- On Windows, a key with a passphrase works, but nothing remembers the
  passphrase: VS Code asks for it each time it connects.
- Update with `torch-update`. It fetches the current version and re-runs the
  installer, which links any commands that are new. An existing `~/.ssh/torch.conf`
  is kept as it is; delete it before re-running to get the current version. (The
one in the Windows `.ssh` folder is written again each time.)
