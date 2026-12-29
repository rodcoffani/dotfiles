#!/usr/bin/env bash
# Launch the XDG default web browser, optionally in a private window.
set -u

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=_menu-common.sh
# shellcheck disable=SC1091
source "$script_dir/_menu-common.sh"

declare -a EXEC_ARGS=()

usage() {
  printf 'Usage: %s [--private]\n' "${0##*/}" >&2
}

resolve_default_desktop() {
  local id=""
  if command -v xdg-settings >/dev/null 2>&1; then
    id=$(xdg-settings get default-web-browser 2>/dev/null) || true
  fi

  if [[ -z $id || $id == default ]]; then
    if command -v xdg-mime >/dev/null 2>&1; then
      id=$(xdg-mime query default x-scheme-handler/https 2>/dev/null) || true
      if [[ -z $id ]]; then
        id=$(xdg-mime query default x-scheme-handler/http 2>/dev/null) || true
      fi
    fi
  fi

  printf '%s\n' "$id"
}

find_desktop_file() {
  local id=$1 dir
  if [[ $id == /* && -f $id ]]; then
    printf '%s\n' "$id"
    return 0
  fi

  local data_home=${XDG_DATA_HOME:-$HOME/.local/share}
  local data_dirs=${XDG_DATA_DIRS:-/usr/local/share:/usr/share}
  local -a dirs=()
  IFS=: read -r -a dirs <<<"$data_home:$data_dirs"

  for dir in "${dirs[@]}"; do
    [[ -n $dir ]] || continue
    if [[ -f $dir/applications/$id ]]; then
      printf '%s\n' "$dir/applications/$id"
      return 0
    fi
  done
  return 1
}

desktop_exec_for_section() {
  local file=$1 section=$2
  awk -v header="[$section]" '
    /^\[/ {
      active = ($0 == header)
      next
    }
    active && /^Exec=/ {
      sub(/^Exec=/, "")
      print
      exit
    }
  ' "$file"
}

desktop_private_exec() {
  local file=$1
  awk '
    function save() {
      if (exec_line != "" &&
          (tolower(section) ~ /private|incognito|inprivate/ ||
           name ~ /private|incognito|inprivate/)) {
        found = exec_line
      }
    }
    /^\[/ {
      save()
      section = $0
      exec_line = ""
      name = ""
      in_action = (section ~ /^\[Desktop Action /)
      next
    }
    in_action && /^Exec=/ {
      exec_line = substr($0, 6)
    }
    in_action && /^Name=/ {
      name = tolower($0)
    }
    END {
      save()
      if (found != "") print found
    }
  ' "$file"
}

split_exec() {
  local line=$1
  local i=0 len=${#line} char next token="" in_quote=0 have_token=0

  EXEC_ARGS=()
  while ((i < len)); do
    char=${line:i:1}
    if ((in_quote)); then
      if [[ $char == "\\" ]]; then
        i=$((i + 1))
        ((i < len)) || break
        next=${line:i:1}
        case $next in
          '"' | "\\" | '`' | '$') token+=$next ;;
          *) token+="\\$next" ;;
        esac
      elif [[ $char == '"' ]]; then
        in_quote=0
      else
        token+=$char
      fi
    else
      if [[ $char == [[:space:]] ]]; then
        if ((have_token)); then
          EXEC_ARGS+=("$token")
          token=""
          have_token=0
        fi
      elif [[ $char == '"' ]]; then
        in_quote=1
        have_token=1
      elif [[ $char == "\\" ]]; then
        i=$((i + 1))
        ((i < len)) || break
        token+=${line:i:1}
        have_token=1
      else
        token+=$char
        have_token=1
      fi
    fi
    i=$((i + 1))
  done

  if ((have_token)); then
    EXEC_ARGS+=("$token")
  fi

  local -a filtered=()
  local arg
  for arg in "${EXEC_ARGS[@]}"; do
    case $arg in
      %%) filtered+=("%") ;;
      %[fFuUdDnNickvm]) ;;
      *) filtered+=("$arg") ;;
    esac
  done
  EXEC_ARGS=("${filtered[@]}")
}

executable_name() {
  local arg
  for arg in "${EXEC_ARGS[@]}"; do
    case $arg in
      env | */env) continue ;;
    esac
    if [[ $arg =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
      continue
    fi
    printf '%s\n' "$arg"
    return 0
  done
  return 1
}

private_flag_for_command() {
  local base=${1,,}
  case $base in
    firefox* | zen*)
      printf '%s\n' "--private-window"
      ;;
    vivaldi* | chromium* | chrome* | google-chrome*)
      printf '%s\n' "--incognito"
      ;;
    opera*)
      printf '%s\n' "--private"
      ;;
    *)
      return 1
      ;;
  esac
}

main() {
  local private=0
  if (($# > 1)); then
    usage
    exit 2
  fi

  case ${1:-} in
    "")
      ;;
    --private)
      private=1
      ;;
    *)
      usage
      exit 2
      ;;
  esac

  local desktop_id file exec_line
  desktop_id=$(resolve_default_desktop)
  if [[ -z $desktop_id ]]; then
    notify "Browser" "No default web browser is configured. Set one with xdg-settings."
    exit 1
  fi

  if ! file=$(find_desktop_file "$desktop_id"); then
    notify "Browser" "Could not find the default browser desktop entry: $desktop_id"
    exit 1
  fi

  if ((private)); then
    exec_line=$(desktop_private_exec "$file")
    if [[ -n $exec_line ]]; then
      split_exec "$exec_line"
    else
      exec_line=$(desktop_exec_for_section "$file" "Desktop Entry")
      if [[ -z $exec_line ]]; then
        notify "Browser" "The desktop entry for $desktop_id has no Exec command."
        exit 1
      fi

      split_exec "$exec_line"
      local command_name flag
      if ! command_name=$(executable_name); then
        notify "Browser" "Could not determine the browser command from $desktop_id."
        exit 1
      fi
      if ! flag=$(private_flag_for_command "${command_name##*/}"); then
        notify "Browser" "Could not find a private-mode option for ${command_name##*/}."
        exit 1
      fi
      EXEC_ARGS+=("$flag")
    fi
  else
    exec_line=$(desktop_exec_for_section "$file" "Desktop Entry")
    if [[ -z $exec_line ]]; then
      notify "Browser" "The desktop entry for $desktop_id has no Exec command."
      exit 1
    fi
    split_exec "$exec_line"
  fi

  if ((${#EXEC_ARGS[@]} == 0)); then
    notify "Browser" "The browser command for $desktop_id is empty."
    exit 1
  fi

  setsid "${EXEC_ARGS[@]}" >/dev/null 2>&1 &
}

main "$@"
