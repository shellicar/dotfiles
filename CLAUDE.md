# CLAUDE.md

Operating context for an agent working in this repo. The human-facing overview is
in `README.md`; this file is the rules of the road for *changing* things here.

(`copilot.instructions.md` is a separate Copilot behavioural protocol — not a
description of this repo.)

## What this is

shellicar's dotfiles, cloned to `~/dotfiles`. Configuration is a **common base +
per-OS overlay**; the OS comes from `get-os.sh` (`wsl` | `macos` | `linux`), the
single source of OS truth.

Each OS has one supported shell: zsh on macOS, bash on Linux and WSL2, and
PowerShell 7 on Windows. Windows is partially supported. `install.sh` doesn't run
there: `setup.ps1` installs its packages with winget, and writes real files in
the home folder that load their versions in `home/windows/`.
Nothing here has to make zsh work on Linux or bash work on macOS.

## Invariants — do not break these

- **The path is the condition.** Per-OS behaviour is selected by filename
  (`os/<os>.rc.sh`, `home/<os>/…`), never by runtime `if [ "$os" = macos ]`. To
  change OS-specific behaviour, edit or add the OS-specific file.
- **Overlays are optional; don't create empty ones.** e.g. `os/wsl.env.sh` exists
  but there is no `os/wsl.rc.sh`. A file exists only when it has content.
- **`install.sh` is one-way and non-clobbering.** It symlinks `home/common` +
  `home/<os>` into `$HOME`, moving any existing real file to `<name>.pre-dotfiles`
  first. Keep it idempotent and re-runnable.
- **`home/macos/.gitconfig` and `home/linux/.gitconfig` are the live `~/.gitconfig`**
  (symlinked). Edits take effect immediately on the running machine.
- **`bin/` tools are dry-run by default.** Anything that deletes, rewrites history
  or force-pushes prints its plan on no args; `--apply` is the only flag that acts.
  Every other flag narrows *what is in the plan*, never causes it to happen.
- **Anything destined for `$HOME` lives under `home/`.** `install.sh` walks that
  tree and nothing else. Directories are linked per-file unless named in
  `is_whole_dir()`, which symlinks the directory itself: `.hammerspoon`, and
  `.config/git/hooks` so a hook added there is live without re-running anything.
- **`.local/` is not linked, and does not need to be.** `.tmux.conf` calls its
  script by repo path, so nothing under it has to exist in `$HOME`.
- **`system/` holds system files by feature.**
  `system/<feature>/` holds everything for one feature, and a path inside it is
  the file's real path: `system/wsl-boot/etc/wsl.conf` is `/etc/wsl.conf`.
  `{{user}}` in a file stands for the username, not `root`. Files here are
  copies of the real files, not links to them, and `install.sh` doesn't touch
  any of it.
  - Each feature's `platforms` file lists the OSes it applies to, one per line
    in `get-os.sh`'s names.
  - A file is owned root:root, at 0755 if git marks it executable and 0644 if
    not, unless `system/.gitattributes` sets `owner=` or `mode=` for its path.
    That file sits outside every feature, so it is never a system file itself.

## How changes land

This is the current design, not a fixed rule, and dotfiles is where it is being
worked out.

- **No pull requests and no issues.** *Why:* this is the chance to strip the
  process back; anything that turns out to be needed is layered back on top.
- The session Stephen talks to squash-merges a branch into local `main` on his
  word.
- Commits to `main` are signed, and the checks run on pushes to `main` as well
  as on pull requests.

## Each kind of content has its own process

- **Commands, their library and tests:** logic that runs, such as
  `home/common/bin/`, `home/common/lib/`, `home/<os>/bin/`, `home/wsl/lib/`,
  `.local/bin/`, `install.sh`, `setup.sh`, `get-os.sh`, `.vscode/sync.mjs`,
  `tests/` and `test.sh`.
  - A new tool's design is agreed with Stephen before it is built.
  - A small change takes the light route by default: an agent makes it on its
    own branch, the suite runs, Stephen looks, and his word merges it. No
    reviewer.
  - The full route when it changes a decision the tool makes, touches the
    dry-run gate, changes what a test asserts, rests on a claim about what git
    does, or would likely take rounds of review: an agent builds it on its own
    branch, a reviewer checks it with fix rounds, each new test is shown to fail
    without the change, the suites run, Stephen looks, and his word merges it.
  - *Why:* the light route is a matchbox, a fixed cost known before you start.
    Review is a spring: its cost grows with each round, as the wire does with
    each coil, and isn't known at the start; a review that passes first time is
    a short spring and costs little. So the question is whether a change is
    likely to take rounds, not only whether to review it. Each round looks
    reasonable on its own; the cost is in how they add up.
  - Stephen's look, on either route: before it merges, he is given the change
    through `git review`. What he looks at is his choice each time: how it fits
    together, the comments, code smells, or all of it. On the full route, a
    reviewer has already checked it, hopefully against what he asked for and
    his skills, so this isn't a PR-style review.
  - The tests get at least the code's scrutiny, because Stephen values them
    more than the code they test.
- **Git hooks** (`home/common/.config/git/hooks/`): always the full route.
  *Why:* they run on every commit and push in every repo on the machine, so a
  broken one blocks everything at once.
- **Live config:** what a program or the shell reads live, such as the
  dotfiles under `home/`, `.gitconfig.d/`, `load.sh`, `context.sh`, `certs.sh`,
  `path.sh`, `os/`, `bash/`, `zsh/`, `.gitignore_global` and `.gitignore`.
  Changed, tried in use, committed directly. No agent review: the machine has
  the change before a reviewer could act. A file both machines read can only be
  tried on the machine making the change.
- **Rarely-run setup**, such as `setup/` (its scripts and their package and
  version lists) and the VS Code settings: the VS Code settings are committed
  directly; setup scripts with logic follow the commands route. Nothing here is
  run before it lands, because a fresh machine is too dear a test.
- **System config** (`system/`): copied from the machine, checked against the
  live file and for secrets, committed. `system.sh` itself is a command.
- **CI** (`.github/`): the commands route. Anything about signature enforcement
  is shown to Stephen.
- **CLAUDE.md and the repo's Claude settings:** drafted with only what was
  asked, and the reason agreed with Stephen beside each rule; an agent checks
  it against Stephen's words and Anthropic's
  [prompting guidance](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices.md);
  shown to him, and lands on his word. The Map, Commands and Testing sections
  change with the code they describe.
  *Why only what was asked:* adding what wasn't asked for erodes trust.
- **Docs**, such as `docs/`, `README.md` and `LICENSE`: changed in the same
  commit as the code they describe. A docs-only fix goes in directly on his
  word. `docs/yubikey.md` records his signing decisions, so it is checked
  against his words.
- **Package files**, such as `package.json`, `pnpm-lock.yaml` and
  `pnpm-workspace.yaml`: changed with whatever needs them. The supply-chain policy in
  `pnpm-workspace.yaml` is shown to Stephen.

**Across every kind:**

- Changes to signing, auth, credentials, or what the machines trust are shown
  to Stephen before they go live, such as the gpg bridge (`home/wsl/bin/gpg-bridge*`,
  `home/wsl/lib/gpg-bridge.sh`), `.gitconfig.d/`, the signing parts of the
  `.gitconfig` files, the CA certificates, and `certs.sh`.
- Anything that widens the sandbox or the permissions in
  `.claude/settings.json` is shown to Stephen.
- Every commit gets a secret scan, because the repo is public.
- Push after every merge or direct commit to `main`, because agents' worktrees
  and the MacBook start from GitHub's `main`, so an unpushed merge or commit
  leaves them on stale files.
- A whole-repo look, when Stephen asks: live files that differ from the repo,
  leftover branches and worktrees.
- A `TODO(claude): undecided:` comment marks a choice built the simplest way
  and left for Stephen to decide. A branch can merge with these in, and merging
  doesn't decide them. *Why:* Stephen defers the decision rather than making it
  at the merge.

## Map

- `install.sh` — symlink installer (`home/` → `$HOME`)
- `setup.sh` → `setup/<os>/setup.sh` — per-OS bootstrap
- `setup.ps1` → `setup/windows/setup.ps1`: the same for Windows, with winget
- `load.sh` — shell-config router (`env` / `interactive` phases)
- `get-os.sh` — OS detection oracle
- `home/common/bin/` — executables linked per-file into `~/bin`, which `path.sh`
  prepends to `PATH` (see Commands)
- `home/common/lib/` — sourced by the commands in `bin/`, linked into `~/lib`.
  `git-common.sh` holds every decision the git commands make: which branches are
  merged, what a detached worktree is, how to bring the trunk in, so a command
  in `bin/` is argument parsing and a call to `main`. `tmux-snapshot.sh` is the
  same for `tmux-snapshot`: saving, the restore plan, the status view, and the
  sweep (the autosave logic that `.local/bin/tmux-snapshot-sweep` drives).
  `system.sh` is the same for the repo root's `system.sh`: each item's state
  and the commands that would bring it into line, as data the printout reads.
  `yubikeys.sh` holds the three serials.
- `tests/` — behavioural tests for the above. No repository is built: `git` is a
  shell function backed by a fake commit graph, so a case states a situation
  directly instead of committing its way to one.
- `home/{common,<os>}/`, `os/`, `setup/<os>/`, `.gitconfig.d/`, `.vscode/`
- `.local/bin/` — not linked into `$HOME`; called by repo path. Holds
  `tmux-snapshot-sweep`, the autosave the OS scheduler runs on a timer (kept off
  PATH because it is machinery, not a command the user runs)
- `system/<feature>/`: files outside `$HOME` (`/etc`, `/usr/local`) as they
  should be on the machine, at their real paths
- `system.sh`: shows what on the machine is out of line with `system/`, and the
  commands that would bring it into line
- `docs/yubikey.md`: hardware-backed signing and auth decisions, and their reasoning
- `docs/git-commands.md`: what the git commands decide, how, and what stops them

## Commands (`home/common/bin/`)

`install.sh` links each file into `~/bin`; `path.sh` prepends that to `PATH`. Git
resolves a file named `git-foo` there as the subcommand `git foo`, no alias needed
— which is why these are scripts rather than `[alias]` entries in
`.gitconfig.d/common`. A one-line alias is the wrong home for anything with real
logic: extract it here instead.

- `git-refresh` — remove what has landed and bring the trunk into what survives,
  picked from an interactive list
- `git-cleanup` — delete local branches, and their worktrees, whose work is
  already in main
- `git-spread` — bring the trunk into every worktree of the repo
- `git-catchup` — bring the trunk into the current branch and push it
- `git-main` — put the default branch at origin's tip and switch to it
- `git-wt-create` — create the sibling worktree `<repo>--<leaf>` and print its
  path
- `git-review`: show a branch against its base in VS Code, in GitLens's Search
  & Compare view
- `azure-files-sync`: keep local folders and Azure Files shares in step, both
  ways, as set in `${XDG_CONFIG_HOME:-~/.config}/azure-files-sync/`
- `gitversion` — GitVersion wrapper
- `tmux-snapshot` — capture and rehydrate a tmux server's layout.
  `tmux-snapshot-sweep` (`.local/bin`, off PATH) is the autosave machinery the
  OS scheduler runs.

`docs/git-commands.md` is the documentation: the model they share, what each one
decides, and what stops it. A script's comments are for someone who did not write
it, and the test for each one is whether that reader needs it, and for what: a
constraint, a trap, or an approach that was tried and failed, so it is not tried
again. Justification argues that a choice was right, which protects whoever made
it and gives the reader nothing to act on. What helps them is the decision
itself, recorded the way an ADR records one: what was chosen, in what context, and
what it rules out. That goes in the commit or the doc, and a comment keeps
to what someone changing the code needs in front of them. Read the header before
changing one, and put what you learn there or in the doc rather than here.
This list says only what a command is for, so that changing how one behaves leaves
this file alone.

## Git

- **Identity/signing**: conditional by remote URL in `.gitconfig.d/`
  (`includeIf "hasconfig:remote.*.url:…"`).
- **Global ignore**: `core.excludesfile` → `~/dotfiles/.gitignore_global` — the
  always-never-commit patterns: `.DS_Store`, `*.log`, `CLAUDE.local.md`,
  `**/.claude/.cc-writes/` (Claude Code's staging folder for saving its own
  config files), `**/.claude/settings.local.json` (Claude Code's local-scope
  settings — personal, never shared), `**/.claude/worktrees/` (Claude Code
  worktrees, each a separate checkout), and `**/.claude/tasks/` and
  `**/.claude/docs/` (working files, never committed; anything that needs to be
  checked in goes in the repo's `docs/`). Other `.claude/` files such as
  `sdk-config.json`, `agents/`, and `skills/` are committable.
- **Two `.claude` adoption levels** (chosen per repo, by context):
  1. *Checked in* (e.g. shellicar, eagers): `.claude/` is committed. Only
     `.claude/.cc-writes/`, `.claude/settings.local.json`, `.claude/worktrees/`,
     `.claude/tasks/`, `.claude/docs/`, and `CLAUDE.local.md` are kept out, by
     the global ignore above.
  2. *Not checked in / not referenced* (hopeventures): the whole `.claude/` is
     kept out per-clone via `.git/info/exclude` (`.claude/`), leaving no trace in
     the repo or its history — not even a `.gitignore` entry naming it.
- Level 2 isn't centralisable: `core.excludesfile` is single-valued (last-wins),
  so a conditional `includeIf` would *replace* rather than stack, and committing
  the ignore would itself be a trace. Hence per-clone `info/exclude`.
- **Hooks**: `core.hooksPath` → `~/.config/git/hooks`, which `install.sh` symlinks
  whole to `home/common/.config/git/hooks`. `pre-push` gates the *remote* ref name
  rather than the local branch (a local checkout can be called anything; what lands
  on the remote is what matters): only `main`, `master` and
  `docs/ fix/ hotfix/ security/ feature/ epic/ review/`.
  `pre-commit` delegates to the repo's own `.git/hooks/pre-commit` when one
  exists, so a per-repo hook still runs. `commit-msg` delegates the same way,
  after adding a `Claude-Session: <id>` trailer to commits made from a Claude Code
  session, and a `Claude-Agent: <id>` one when a subagent made it, but only where
  `claude.sessionTrailer = true` is set (per org, in `.gitconfig.d/<org>`). The
  subagent's ID comes from the `commit-agent` mod in `skills-baseline`. Lines
  already there are replaced, so after an amend they name who amended it.
- **`[cleanup]` is per org, set beside `user.email`**: `git-cleanup` reads
  `cleanup.subscription`, a subscription in the ADO org's tenant, which is what
  selects the identity to mint an ADO token as. Without it the PR check is skipped
  rather than run as whichever account happens to be default. Add
  `cleanup.azconfig` (a private `AZURE_CONFIG_DIR`) only where two orgs need
  different identities on the *same* subscription — one profile holds one login
  per subscription, so the second login evicts the first. Never set either
  globally.

## VS Code (gotcha)

- `.vscode/settings.json` is **merged** into the live settings, not symlinked —
  VS Code writes machine-local state into that file, so a symlink would pump it
  back into the repo. It is the **single source** for every OS: the per-OS keys
  (`terminal.integrated.defaultProfile.osx`/`.linux`/`.windows`) are distinct
  setting IDs that each host self-selects, so only the *destination path* is
  platform-specific — not the settings.
- `.vscode/sync.mjs` does the merge. **Dry-run is the default (no args) and
  doubles as a drift view; `--apply` WRITES** (timestamped backup first).
  It deep-merges the repo source into the live file, **preserving machine-local
  keys** (repo values win only on the keys the source defines). OS decides the
  target path only (macOS, Git Bash, WSL; native Linux is not synced).

## Testing

`./test.sh` parses every shell script here, then shellchecks it, then runs the
behavioural suite in `tests/`. Run it after changing one.

It exits 1 on this tree today and always has, on a standing set of deliberate
shellcheck findings: mostly `local` (not POSIX, used throughout on purpose) and
unquoted expansions that are meant to split. Every one of those classes has a
counterpart on main, so none of them is new. The exit status therefore cannot
tell you a test failed. The suite prints its own verdict instead, `tests: N
passed` or `tests: N of M FAILED`, and that line is what to read. The bar for a
change is no new finding *class*, not a clean exit, which is why the count is
not written down here: it moves with every line added and the classes do not.

It exits 64 when it cannot lint at all —
never 0 for "did not actually run". Targets are
found with `file`, not by extension, because most scripts here are commands on
`PATH` with no extension. shellcheck comes from Homebrew on every OS, through
the shared `setup/Brewfile`, and without it `./test.sh` exits 64. Homebrew
installs the latest release, so two machines can run different versions;
`./test.sh` prints the one it ran with, so a finding seen on one machine and
not another can be traced to it.

The scripts are POSIX `sh`, and the environments span BSD and GNU coreutils, so a
GNU-only flag to `sed` or `date` passes on Linux and fails on the Mac.

`tests/integration/run.sh` is the other half, and is not part of `./test.sh`: it
needs docker. It builds real repositories in a container and runs the commands
against them for real. Two kinds of thing belong here rather than in `tests/`,
and both for the same reason, that the answer has to come from git and not from
us: carrying a plan out, because deciding and doing are different code and the
pure suite can only reach the first; and any claim about what git itself does,
which is checked by predicting it and then attempting the operation. The
container is what makes running it safe: it deletes branches and worktrees for
real, and none of them are yours. It skips with a message when docker is absent.

`tests/sync/run.sh` tests `azure-files-sync`'s library, and is not part of
`./test.sh` either. It needs rclone and git, and runs the real rclone (bisync
included) against two local folders it makes, one standing in for the Azure
Files share, so it never contacts Azure. It covers how a resync treats files
that differ on the two sides, and `keep-local` / `keep-remote`. Run it after
changing `azure-files-sync` or `home/common/lib/azure-files-sync.sh`. A missing
rclone exits 64; it never skips.

`tests/tmux/run.sh` tests `tmux-snapshot` against a real tmux, and is not part
of `./test.sh` either. It needs docker: each case runs in a fresh container
built from `tests/tmux/Dockerfile` (alpine with tmux, no Node), with the repo
mounted read-only, so the servers it starts and kills are never yours. It
prints the tmux version it ran against. It covers save, kill and restore round
trips, sessions named `""`, names holding `:` or `.`, a newline in a pane's
cwd (pane records end with the ASCII record separator, not a newline), a US or
RS inside a cwd (saved as `_`), the `@snapshot-error` mark and the status bar
segment, a version 2 snapshot whose records carry `@title`, `@colour`,
`@state`, `@role` and `@status` (restored without setting them), a pane running
Claude Code resumed by its session id (a stand-in `claude` script writes the
session file, and a stale file is ignored), a Claude started by a stand-in
`orchestrator-launch` resumed through it in its own config folder, a Claude
that died in a server still running resumed in its pane while a live one is
reported ok (the pane respawned in its saved folder, a line half typed at the
old prompt dropped, Claude the new shell's child, a pane in copy mode skipped, a
pane opened with its own command not running it again, and default-command used
when set), the old JSON files
being left alone, and the sweep against a real server (saving a due server,
holding a too-new one, the throttle across a restart, and the `SNAPSHOT STALE`
segment showing, clearing, and still rendering after the socket is deleted). The unit cases in
`tests/cases/` fake tmux with `tests/fake-tmux.sh`, including the sweep's gate
logic (first-save hold, throttle with its grace, liveness skip, unset handling);
anything about how tmux itself treats an argument belongs here instead. Run it
after changing `tmux-snapshot`, `tmux-snapshot-sweep` or
`home/common/lib/tmux-snapshot.sh`. A missing docker, or an image that will not
build, exits 64; it never skips.

`tests/system/run.sh` tests `system.sh` against real files owned by root, and is
not part of `./test.sh` either. It needs docker: each case runs in a fresh
Ubuntu 24.04 container built from `tests/system/Dockerfile`, sets up files
under the container's `/etc` and `/usr/local`, and runs `system.sh --plan` as an
ordinary user against a copy of the repo with a real git index. It covers each
file state read from real files, the sudoers mode from the real
`system/.gitattributes`, that the targets are unchanged and `sudo` never
called, that an interrupted run leaves no temporary files, and that the
planned link for a masked unit refuses a folder at its path. Unit state is
not covered there: tried as PID 1 in the rootless docker on the WSL machine
with `--cgroupns=private`, systemd exited because `/sys/fs/cgroup` was
read-only, so the unit cases in `tests/cases/` fake unit
state with a `systemctl` in `tests/fake-system.sh`. Run it after changing
`system.sh` or `home/common/lib/system.sh`. A missing docker, or an image that
will not build, exits 64; it never skips.

`tests/windows/run.ps1` tests `setup/windows/setup.ps1`, and is not part of
`./test.sh` either. It uses a temporary home folder and stand-ins for the
programs the script runs and the machine settings it writes, so it changes
nothing on the machine. Run it
after changing that script, in both Windows PowerShell 5.1 (the only one on a new
machine) and 7.

A case in `tests/cases/` builds no repository. It sources the library, replaces
`git` with a shell function backed by a fake commit graph, and asserts on what
came back. Two rules earn their keep: assert on state rather than on which
commands were issued, so a rewrite that reaches the same end still passes; and
model reachability properly, because a case that stubs `rev-list` can describe a
repository git cannot produce, and one written that way stayed green while the
behaviour it claimed to cover was broken.
