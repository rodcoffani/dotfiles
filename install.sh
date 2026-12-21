#!/usr/bin/env bash
set -euo pipefail

DOTFILES_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${HOME:?HOME is not set}"

usage() {
  cat <<'EOF'
Usage: ./install.sh [--simulate] [--unstow] [package...]

Stow dotfiles packages into $HOME.

Options:
  --simulate, -n   Dry run: do not make any changes
  --unstow         Remove stow symlinks for packages
  --help, -h       Show this help

With no package names, all packages are used.
EOF
}

simulate=false
unstow=false
packages=()

for arg in "$@"; do
  case "$arg" in
    --simulate|-n) simulate=true ;;
    --unstow) unstow=true ;;
    --help|-h) usage; exit 0 ;;
    --) ;;
    -*) echo "Unknown option: $arg" >&2; usage >&2; exit 2 ;;
    *) packages+=("$arg") ;;
  esac
done

if ! command -v stow >/dev/null 2>&1; then
  echo "stow is required but not installed. Install it with: sudo pacman -S stow" >&2
  exit 1
fi

all_packages=()
while IFS= read -r dir; do
  all_packages+=("$dir")
done < <(find "$DOTFILES_DIR" -mindepth 1 -maxdepth 1 -type d ! -name '.git' -printf '%f\n' | sort)

if [[ ${#all_packages[@]} -eq 0 ]]; then
  echo "No packages found in $DOTFILES_DIR" >&2
  exit 1
fi

if [[ ${#packages[@]} -eq 0 ]]; then
  packages=("${all_packages[@]}")
else
  for pkg in "${packages[@]}"; do
    found=false
    for known in "${all_packages[@]}"; do
      if [[ "$pkg" == "$known" ]]; then
        found=true
        break
      fi
    done
    if [[ "$found" != true ]]; then
      echo "Unknown package: $pkg" >&2
      echo "Available packages: ${all_packages[*]}" >&2
      exit 2
    fi
  done
fi

stow_args=(--dir="$DOTFILES_DIR" --target="$TARGET")
if [[ "$unstow" == true ]]; then
  stow_args+=(--delete)
else
  stow_args+=(--restow)
fi

echo "Packages: ${packages[*]}"
echo "Target:   $TARGET"

if [[ "$simulate" == true ]]; then
  echo "Simulating..."
  stow --simulate "${stow_args[@]}" "${packages[@]}"
  echo "Simulation complete."
  exit 0
fi

echo "Checking for conflicts..."
if ! preflight_output="$(stow --simulate "${stow_args[@]}" "${packages[@]}" 2>&1)"; then
  printf '%s\n' "$preflight_output" >&2
  echo "Aborting: stow reported conflicts or errors. No files were changed." >&2
  exit 1
fi

stow "${stow_args[@]}" "${packages[@]}"

if [[ "$unstow" == true ]]; then
  echo "Unstowed: ${packages[*]}"
else
  echo "Stowed: ${packages[*]}"
  echo "Run ./setup-local.sh to configure your Git identity and generate the XCompose file."
fi
