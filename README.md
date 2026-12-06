# MacDevSetup

One script to set up a Mac for development.

## Usage

```bash
./setup.sh --dry-run     # preview, changes nothing
./setup.sh               # install everything
./setup.sh core security # install selected groups only
```

Re-running is safe: installed items are skipped. Failed steps are listed at the end.

## What gets installed

| Group | Contents |
|---|---|
| `core` | git, gh, Go, uv (Python), fnm (Node), AWS CLI, jq, yq, ripgrep, fzf, wget, tree, git-lfs, ruff, Docker Desktop, Claude Code, Ollama |
| `apps` | VS Code, Chrome, Brave, Firefox, Obsidian, Meld, UTM, VirtualBox, DisplayLink Manager |
| `security` | Burp Suite |

Homebrew is installed first if missing. The `core` group also installs Python through uv, the latest Node LTS through fnm, enables corepack and sets up Git LFS.

The script adds the Homebrew line to `~/.zprofile` and the fnm line to `~/.zshrc`. `git lfs install` adds the LFS filter to your global Git config.

## After running

- Some installs ask for your password.
- Open Docker Desktop, VirtualBox and DisplayLink Manager once and approve any permissions macOS asks for.
- Sign in where needed: `gh auth login`, `aws configure`, `claude`.
- Open Ollama once, then download a model with `ollama pull <model>`.
- Use Burp Suite only on systems you own or are authorized to test.

## Uninstall

```bash
./uninstall.sh --dry-run   # preview
./uninstall.sh             # asks before removing
```

`setup.sh` records what it installs in `~/.macdevsetup-manifest`, and `uninstall.sh` removes only those items, plus the fnm line and Git LFS settings if the setup added them. Anything that was already on the Mac is left alone.

Kept on purpose: Homebrew and its line in `~/.zprofile`, dependencies pulled in by Homebrew, app data and settings, downloaded Ollama models, and the Node and Python versions installed by fnm and uv.

## Possible additions

- DevOps: kubectl, helm, k9s, terraform
- Shell: Oh My Zsh or starship, tmux, bat
- Data: PostgreSQL, Redis, ClickHouse
- Apps: iTerm2, Postman, Rectangle, a password manager
