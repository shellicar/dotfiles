# dotfiles

shellicar's dotfiles. Cloned to `~/dotfiles`.

(For agents working in this repo, see `CLAUDE.md`.)

## Model

Config is layered: a shared **common** base plus a **per-OS overlay**. The OS is
detected by `get-os.sh` — one of `wsl`, `macos`, `linux`. The path/filename *is*
the condition; there is no runtime `if macos` branching, and overlay files exist
only when there's something to put in them.

Each OS has one supported shell: zsh on macOS, bash on Linux and WSL2. Windows is
partially supported: only its git config, with signing, and its psmux config, in
`home/windows/`. `install.sh` doesn't run there: `setup.ps1` writes a real
`~/.gitconfig` and `~/.psmux.conf` that load those files.
Nothing here has to make zsh work on Linux or bash work on macOS.

## Setup

- `./install.sh` — symlinks `home/common/`, then on WSL `home/linux/`, then
  `home/<os>/` into `$HOME`. Idempotent and re-runnable. An existing real file
  is moved to `<name>.pre-dotfiles` before linking, so nothing is clobbered.
  Afterwards it reports, without deleting anything, the dead links and
  `.pre-dotfiles` backups in the folders it linked into on that run, and
  anything in `~/bin` and `~/lib` it did not link, each with the command that
  deletes it. A path it could not link because the path and its backup are
  both there gets a warning to move one of them aside, and no command. A
  folder the repo no longer links into is not looked at.
- `./setup.sh` — per-OS bootstrap via `setup/<os>/setup.sh`. Both OSes install
  Homebrew and the shared `setup/Brewfile`; macOS adds its own
  `setup/macos/Brewfile`, and Linux first installs APT packages from
  `setup/linux/packages`. pnpm comes from its own installer, at the major in
  `setup/versions`. Safe to run on a bare machine.
- `./setup.ps1` (Windows): installs `setup/windows/packages.json` with winget,
  writes the `~/.gitconfig`, `~/.psmux.conf` and PowerShell 7 profile that load
  `home/windows/`, marks the signing key trusted, and sets uv to use only its
  own Pythons. It installs fnm, which the profile loads, and pnpm with its own
  installer at the major in `setup/versions`. Clone to
  `~/dotfiles` first. A config already there is moved to `<name>.pre-dotfiles`.
  Where scripts are blocked: `powershell -ExecutionPolicy Bypass -File setup.ps1`.

## Shell config

Sourced through `load.sh` in two phases:

- `env` — `env.sh` → `os/<os>.env.sh` → `certs.sh` → `path.sh`
- `interactive [<shell>]` — `common.sh` → `os/<os>.rc.sh` → `<shell>/interactive.<shell>`;
  without a shell, only `common.sh` and `os/<os>.rc.sh`

## Layout

- `home/common/`, `home/<os>/` — files symlinked into `$HOME`
- `os/` — per-OS `env`/`rc` fragments
- `setup/` — bootstrap: what both OSes share (`Brewfile`, `versions`, the
  install and check scripts), and `setup/<os>/` for each OS's own
  (`setup.sh`, macOS's `Brewfile`, Linux's `packages`)
- `.gitconfig.d/` — per-context git config (see Git)
- `.vscode/` — VS Code settings sync
- `home/common/bin/` — commands linked onto `PATH`, including the git ones (see
  `docs/git-commands.md`)
- `docs/`: decisions and their reasoning (see `docs/yubikey.md`)

## Git

- **Identity & signing** are conditional on the remote URL, via a per-context file
  in `.gitconfig.d/` selected by `includeIf "hasconfig:remote.*.url:…"`.
- **Global ignore** is managed: `core.excludesfile` → `~/dotfiles/.gitignore_global`
  — the always-never-commit bits: `.DS_Store`, `*.log`, `CLAUDE.local.md`,
  `**/.claude/.cc-writes/` (Claude Code's staging folder for its own config saves),
  `**/.claude/settings.local.json` (Claude Code's personal local settings), and
  `**/.claude/worktrees/` (Claude Code worktrees).
- **Two `.claude` adoption levels:**
  - *Checked in* (shellicar, eagers): `.claude/` is committed; only `.claude/.cc-writes/`, `.claude/worktrees/`,
    `.claude/settings.local.json`, and `CLAUDE.local.md` are kept out. Other
    files like `.claude/sdk-config.json` are committed.
  - *Not checked in* (hopeventures): the whole `.claude/` is kept out per-clone
    via `.git/info/exclude`, leaving no trace in the repo — not even a `.gitignore`
    entry naming it. (Not centralisable: `core.excludesfile` is single-valued, and
    a committed ignore would itself be a trace.)

## VS Code

`.vscode/settings.json` is **merged** into the live settings, not symlinked —
VS Code writes machine-local state (paths, connections) into that file. Run
`.vscode/sync.mjs`: dry-run by default, `--apply` **writes**.
