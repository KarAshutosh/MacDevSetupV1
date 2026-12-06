#!/bin/bash
# Mac development setup. Safe to re-run: anything already installed is skipped.
# Written for the stock macOS bash 3.2.
set -uo pipefail

CORE_FORMULAE=(git gh go uv fnm awscli jq yq ripgrep fzf wget tree git-lfs ruff)

# Casks are "token|App name|command". The app name and the optional command
# detect installs made outside Homebrew. Leave the app name empty for CLI-only casks.
CORE_CASKS=(
  "docker-desktop|Docker.app|docker"
  "claude-code||claude"
  "ollama-app|Ollama.app|ollama"
)
APPS_CASKS=(
  "visual-studio-code|Visual Studio Code.app"
  "google-chrome|Google Chrome.app"
  "brave-browser|Brave Browser.app"
  "firefox|Firefox.app"
  "obsidian|Obsidian.app"
  "meld|Meld.app"
  "utm|UTM.app"
  "virtualbox|VirtualBox.app"
  "displaylink|DisplayLink Manager.app"
)
SECURITY_CASKS=("burp-suite|Burp Suite Community Edition.app")

# What this script installed or changed, so uninstall.sh can undo only that.
MANIFEST="$HOME/.macdevsetup-manifest"
FNM_LINE='eval "$(fnm env --use-on-cd --shell zsh)"'

DRY_RUN=0
RUN_CORE=0
RUN_APPS=0
RUN_SECURITY=0
FAILED=()

usage() {
  cat <<'EOF'
Usage: ./setup.sh [--dry-run] [core] [apps] [security]

With no group named, all groups are installed.
  --dry-run   show what would be done without changing anything
EOF
}

log()  { printf '\n==> %s\n' "$*"; }
info() { printf '    %s\n' "$*"; }

# Run a command, or only print it in a dry run. Failures are collected.
run() {
  if [ "$DRY_RUN" -eq 1 ]; then
    info "would run: $*"
    return 0
  fi
  if ! "$@"; then
    FAILED+=("$*")
    return 1
  fi
}

record() {
  [ "$DRY_RUN" -eq 1 ] && return 0
  grep -qxF -- "$1" "$MANIFEST" 2>/dev/null && return 0
  printf '%s\n' "$1" >>"$MANIFEST" || FAILED+=("write $MANIFEST")
}

# Append a line to a file unless that exact line is already there.
add_line() {
  local line="$1" file="$2"
  if [ -f "$file" ] && grep -qxF -- "$line" "$file"; then
    return 0
  fi
  if [ "$DRY_RUN" -eq 1 ]; then
    info "would add to $file: $line"
    return 0
  fi
  if ! printf '\n%s\n' "$line" >>"$file"; then
    FAILED+=("write $file")
    return 1
  fi
}

load_brew() {
  local brew_bin
  for brew_bin in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [ -x "$brew_bin" ]; then
      eval "$("$brew_bin" shellenv)"
      add_line "eval \"\$($brew_bin shellenv)\"" "$HOME/.zprofile"
      return 0
    fi
  done
  return 1
}

ensure_brew() {
  log "Homebrew"
  if load_brew; then
    info "already installed"
    return
  fi
  if [ "$DRY_RUN" -eq 1 ]; then
    info "would install Homebrew"
    return
  fi
  local installer
  installer="$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" || {
    echo "Could not download the Homebrew installer." >&2
    exit 1
  }
  /bin/bash -c "$installer" && load_brew || {
    echo "Homebrew installation failed." >&2
    exit 1
  }
}

install_formula() {
  local name="$1"
  if command -v brew >/dev/null 2>&1 && brew list --formula "$name" >/dev/null 2>&1; then
    info "skip $name (installed)"
    return
  fi
  info "install $name"
  run brew install --formula "$name" && record "formula $name"
}

install_cask() {
  local token app cmd
  IFS='|' read -r token app cmd <<<"$1"
  if command -v brew >/dev/null 2>&1 && brew list --cask "$token" >/dev/null 2>&1; then
    info "skip $token (installed)"
    return
  fi
  if [ -n "$app" ] && { [ -d "/Applications/$app" ] || [ -d "$HOME/Applications/$app" ]; }; then
    info "skip $token ($app exists, not managed by Homebrew)"
    return
  fi
  if [ -n "${cmd:-}" ] && command -v "$cmd" >/dev/null 2>&1; then
    info "skip $token ($cmd command already available)"
    return
  fi
  info "install $token"
  run brew install --cask "$token" && record "cask $token"
}

setup_core() {
  log "Core tools"
  local item
  for item in "${CORE_FORMULAE[@]}"; do install_formula "$item"; done
  for item in "${CORE_CASKS[@]}"; do install_cask "$item"; done

  log "Git LFS"
  if git config --global --get filter.lfs.clean >/dev/null 2>&1; then
    info "skip (already configured)"
  else
    run git lfs install && record "git-lfs-config"
  fi

  log "Python (uv)"
  run uv python install

  log "Node (fnm)"
  if ! grep -qxF -- "$FNM_LINE" "$HOME/.zshrc" 2>/dev/null; then
    add_line "$FNM_LINE" "$HOME/.zshrc" && record "fnm-zshrc-line"
  fi
  if [ "$DRY_RUN" -eq 1 ]; then
    info "would install the latest Node LTS, make it the default and enable corepack"
    return
  fi
  if ! command -v fnm >/dev/null 2>&1; then
    FAILED+=("Node setup: fnm is not available")
    return
  fi
  eval "$(fnm env --shell bash)"
  # Stop here on failure so npm never touches a Node that fnm does not manage.
  run fnm install --lts || return
  run fnm default lts-latest || return
  run fnm use lts-latest || return
  run npm install -g corepack || return
  run corepack enable
}

setup_apps() {
  log "Apps"
  local item
  for item in "${APPS_CASKS[@]}"; do install_cask "$item"; done
}

setup_security() {
  log "Security"
  local item
  for item in "${SECURITY_CASKS[@]}"; do install_cask "$item"; done
}

main() {
  local arg
  for arg in "$@"; do
    case "$arg" in
      --dry-run)  DRY_RUN=1 ;;
      core)       RUN_CORE=1 ;;
      apps)       RUN_APPS=1 ;;
      security)   RUN_SECURITY=1 ;;
      -h|--help)  usage; exit 0 ;;
      *)          echo "Unknown argument: $arg" >&2; usage >&2; exit 2 ;;
    esac
  done
  if [ $((RUN_CORE + RUN_APPS + RUN_SECURITY)) -eq 0 ]; then
    RUN_CORE=1 RUN_APPS=1 RUN_SECURITY=1
  fi

  if [ "$(uname -s)" != "Darwin" ]; then
    echo "This script only runs on macOS." >&2
    exit 1
  fi

  ensure_brew
  [ "$RUN_CORE" -eq 1 ] && setup_core
  [ "$RUN_APPS" -eq 1 ] && setup_apps
  [ "$RUN_SECURITY" -eq 1 ] && setup_security

  log "Done"
  if [ "${#FAILED[@]}" -gt 0 ]; then
    info "These steps failed:"
    for arg in "${FAILED[@]}"; do info "- $arg"; done
    exit 1
  fi
  info "Open a new terminal to load the shell changes."
}

main "$@"
