#!/bin/bash
# Undo setup.sh. Removes only what setup.sh recorded in its manifest, so tools
# that were on this Mac before the setup are left alone.
set -uo pipefail

MANIFEST="$HOME/.macdevsetup-manifest"
FNM_LINE='eval "$(fnm env --use-on-cd --shell zsh)"'

DRY_RUN=0
ASSUME_YES=0
FAILED=()

usage() {
  cat <<'EOF'
Usage: ./uninstall.sh [--dry-run] [--yes]

  --dry-run   show what would be removed without changing anything
  --yes       do not ask for confirmation
EOF
}

log()  { printf '\n==> %s\n' "$*"; }
info() { printf '    %s\n' "$*"; }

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

# Drop an entry from the manifest once it has been undone.
forget() {
  [ "$DRY_RUN" -eq 1 ] && return 0
  local rest
  rest="$(grep -vxF -- "$1" "$MANIFEST")"
  printf '%s\n' "$rest" | sed '/^$/d' >"$MANIFEST"
}

load_brew() {
  command -v brew >/dev/null 2>&1 && return 0
  local brew_bin
  for brew_bin in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [ -x "$brew_bin" ]; then
      eval "$("$brew_bin" shellenv)"
      return 0
    fi
  done
  return 1
}

remove_package() {
  local kind="$1" name="$2"
  if ! brew list "--$kind" "$name" >/dev/null 2>&1; then
    info "skip $name (already removed)"
    forget "$kind $name"
    return
  fi
  info "uninstall $name"
  run brew uninstall "--$kind" "$name" </dev/null && forget "$kind $name"
}

remove_fnm_line() {
  local file="$HOME/.zshrc" rest
  if ! grep -qxF -- "$FNM_LINE" "$file" 2>/dev/null; then
    forget "fnm-zshrc-line"
    return
  fi
  if [ "$DRY_RUN" -eq 1 ]; then
    info "would remove the fnm line from $file"
    return
  fi
  rest="$(grep -vxF -- "$FNM_LINE" "$file")"
  # Write in place so a symlinked .zshrc and its permissions are kept.
  if printf '%s\n' "$rest" >"$file"; then
    info "removed the fnm line from $file"
    forget "fnm-zshrc-line"
  else
    FAILED+=("edit $file")
  fi
}

main() {
  local arg
  for arg in "$@"; do
    case "$arg" in
      --dry-run)  DRY_RUN=1 ;;
      --yes)      ASSUME_YES=1 ;;
      -h|--help)  usage; exit 0 ;;
      *)          echo "Unknown argument: $arg" >&2; usage >&2; exit 2 ;;
    esac
  done

  if [ ! -s "$MANIFEST" ]; then
    echo "Nothing to uninstall: setup.sh has not recorded any changes ($MANIFEST)."
    exit 0
  fi
  if ! load_brew; then
    echo "Homebrew was not found, so nothing can be uninstalled." >&2
    exit 1
  fi

  log "Recorded by setup.sh"
  local entries=() line
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    entries+=("$line")
    info "$line"
  done <"$MANIFEST"

  if [ "$DRY_RUN" -eq 0 ] && [ "$ASSUME_YES" -eq 0 ]; then
    local reply=""
    printf '\nRemove all of the above? [y/N] '
    read -r reply || true
    case "$reply" in
      y|Y|yes) ;;
      *) echo "Cancelled."; exit 0 ;;
    esac
  fi

  log "Uninstalling"
  # Git LFS settings go first, while git-lfs is still installed.
  for line in "${entries[@]}"; do
    if [ "$line" = "git-lfs-config" ]; then
      run git lfs uninstall && forget "$line"
    fi
  done
  # Newest first.
  local i
  for ((i = ${#entries[@]} - 1; i >= 0; i--)); do
    line="${entries[$i]}"
    case "$line" in
      "formula "*)     remove_package formula "${line#formula }" ;;
      "cask "*)        remove_package cask "${line#cask }" ;;
      fnm-zshrc-line)  remove_fnm_line ;;
      git-lfs-config)  ;;
      *)               info "ignoring unknown entry: $line" ;;
    esac
  done

  log "Done"
  if [ "${#FAILED[@]}" -gt 0 ]; then
    info "These steps failed and stay recorded, so you can run this again:"
    for arg in "${FAILED[@]}"; do info "- $arg"; done
    exit 1
  fi
  [ "$DRY_RUN" -eq 1 ] || rm -f "$MANIFEST"
  info "Homebrew itself and your app data were kept."
}

main "$@"
