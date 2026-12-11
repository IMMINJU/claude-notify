#!/usr/bin/env bash
# Claude Notify — Native desktop notifications for Claude Code
# https://github.com/IMMINJU/claude-notify

set -euo pipefail

CONFIG_DIR="$HOME/.claude-notify"
CONFIG_FILE="$CONFIG_DIR/config.json"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# ── JSON helpers (no jq dependency) ──────────────────

json_get() {
  # Extract a simple string value from JSON by key
  # Usage: json_get "$json" "key"
  local json="$1" key="$2"
  echo "$json" | grep -o "\"$key\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" | head -1 | sed "s/\"$key\"[[:space:]]*:[[:space:]]*\"//;s/\"$//" || true
}

# ── Theme ────────────────────────────────────────────

load_theme_name() {
  if [[ -f "$CONFIG_FILE" ]]; then
    local name
    name=$(json_get "$(cat "$CONFIG_FILE")" "theme")
    echo "${name:-default}"
  else
    echo "default"
  fi
}

get_theme_dir() {
  local name="$1"
  # User theme first
  if [[ -d "$CONFIG_DIR/themes/$name" && -f "$CONFIG_DIR/themes/$name/messages.json" ]]; then
    echo "$CONFIG_DIR/themes/$name"
    return
  fi
  # Built-in theme
  if [[ -d "$SCRIPT_DIR/themes/$name" && -f "$SCRIPT_DIR/themes/$name/messages.json" ]]; then
    echo "$SCRIPT_DIR/themes/$name"
    return
  fi
  # Fallback to default
  echo "$SCRIPT_DIR/themes/default"
}

get_message() {
  local theme_dir="$1" event_key="$2" field="$3"
  # messages[event_key][field], whether the file is pretty-printed or one line:
  # join lines, cut out the event's { ... } block (braces inside strings such
  # as "{error}" are skipped), then read the field from it
  local block
  block=$(tr -d '\r\n' < "$theme_dir/messages.json" \
    | grep -oE "\"$event_key\"[[:space:]]*:[[:space:]]*\\{([^}\"]|\"[^\"]*\")*\\}" | head -1 || true)
  json_get "$block" "$field"
}

get_icon() {
  local theme_dir="$1"
  if [[ -f "$theme_dir/icon.png" ]]; then
    echo "$theme_dir/icon.png"
  elif [[ -f "$SCRIPT_DIR/themes/default/icon.png" ]]; then
    echo "$SCRIPT_DIR/themes/default/icon.png"
  fi
}

# ── Project label ────────────────────────────────────

project_label() {
  # Folder name of the session's working directory, e.g. "claude-notify"
  local cwd="$1"
  [[ -z "$cwd" ]] && return
  cwd="${cwd//\\\\//}"   # JSON-escaped Windows backslashes -> /
  cwd="${cwd%/}"
  echo "${cwd##*/}"
}

# ── Notification (platform-specific) ─────────────────
# Title and body are passed as arguments / environment variables, never
# spliced into AppleScript or PowerShell code, so quotes and $ are safe.

APP_NAME="Claude Code"
WINDOWS_APP_ID="ClaudeNotify"   # registry key under HKCU\Software\Classes\AppUserModelId

show_notification() {
  local title="$1" body="$2" icon="${3:-}" project="${4:-}"
  [[ -n "$icon" && ! -f "$icon" ]] && icon=""

  case "$(uname -s)" in
    Darwin)
      # Project name goes in the subtitle line
      osascript \
        -e 'on run argv' \
        -e 'display notification (item 2 of argv) with title (item 1 of argv) subtitle (item 3 of argv)' \
        -e 'end run' \
        "$title" "$body" "$project" 2>/dev/null || true
      ;;
    Linux)
      local args=(-a "$APP_NAME")
      [[ -n "$icon" ]] && args+=(-i "$icon")
      [[ -n "$project" ]] && title="$title · $project"
      notify-send "${args[@]}" "$title" "$body" 2>/dev/null || true
      ;;
    MINGW*|MSYS*|CYGWIN*|*_NT*)
      # The app ID is (re)registered on every call so the toast header reads
      # "Claude Code" with the theme icon instead of "Windows PowerShell".
      # The project name goes in the small attribution line at the bottom.
      local win_icon=""
      [[ -n "$icon" ]] && win_icon=$(cygpath -w "$icon" 2>/dev/null || echo "$icon")
      CN_TITLE="$title" CN_BODY="$body" CN_ICON="$win_icon" CN_PROJECT="$project" \
      CN_APP_ID="$WINDOWS_APP_ID" CN_APP_NAME="$APP_NAME" \
      powershell.exe -NoProfile -ExecutionPolicy Bypass -Command '
        $key = "HKCU:\Software\Classes\AppUserModelId\$env:CN_APP_ID"
        New-Item -Path $key -Force | Out-Null
        Set-ItemProperty -Path $key -Name DisplayName -Value $env:CN_APP_NAME
        if ($env:CN_ICON) { Set-ItemProperty -Path $key -Name IconUri -Value $env:CN_ICON }

        [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
        [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom, ContentType = WindowsRuntime] | Out-Null
        $esc = { param($s) [System.Security.SecurityElement]::Escape($s) }
        $image = ""
        if ($env:CN_ICON) { $image = "<image placement=""appLogoOverride"" src=""$(& $esc $env:CN_ICON)""/>" }
        $attribution = ""
        if ($env:CN_PROJECT) { $attribution = "<text placement=""attribution"">$(& $esc $env:CN_PROJECT)</text>" }
        $template = "<toast><visual><binding template=""ToastGeneric"">$image<text>$(& $esc $env:CN_TITLE)</text><text>$(& $esc $env:CN_BODY)</text>$attribution</binding></visual><audio src=""ms-winsoundevent:Notification.Default""/></toast>"
        $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
        $xml.LoadXml($template)
        $toast = [Windows.UI.Notifications.ToastNotification]::new($xml)
        [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($env:CN_APP_ID).Show($toast)
      ' 2>/dev/null || true
      ;;
  esac
}

# ── Event handling ───────────────────────────────────

handle_event() {
  local input
  input=$(cat)

  [[ -z "$input" ]] && return

  local hook_event event_key
  hook_event=$(json_get "$input" "hook_event_name")
  case "$hook_event" in
    Stop)        event_key="stop" ;;
    StopFailure) event_key="stop_failure" ;;
    *) return ;;
  esac

  # Message from the active theme; fall back to the default theme
  # (e.g. an older custom theme without "stop_failure")
  local theme_dir title body
  theme_dir=$(get_theme_dir "$(load_theme_name)")
  title=$(get_message "$theme_dir" "$event_key" "title")
  body=$(get_message "$theme_dir" "$event_key" "body")
  if [[ -z "$title" ]]; then
    title=$(get_message "$SCRIPT_DIR/themes/default" "$event_key" "title")
    body=$(get_message "$SCRIPT_DIR/themes/default" "$event_key" "body")
  fi

  if [[ "$event_key" == "stop_failure" ]]; then
    local error
    error=$(json_get "$input" "error")
    body="${body//\{error\}/${error:-unknown error}}"
  fi

  # Project folder name, so parallel sessions are distinguishable
  local project
  project=$(project_label "$(json_get "$input" "cwd")")

  show_notification "$title" "$body" "$(get_icon "$theme_dir")" "$project"
}

# ── Theme CLI ────────────────────────────────────────

theme_list() {
  local current
  current=$(load_theme_name)

  echo "Available themes:"
  echo ""

  # Built-in themes
  for dir in "$SCRIPT_DIR"/themes/*/; do
    [[ -f "$dir/messages.json" ]] || continue
    local name
    name=$(basename "$dir")
    if [[ "$name" == "$current" ]]; then
      echo "  * $name (active)"
    else
      echo "    $name"
    fi
  done

  # User themes
  for dir in "$CONFIG_DIR"/themes/*/; do
    [[ -d "$dir" && -f "$dir/messages.json" ]] || continue
    local name
    name=$(basename "$dir")
    # Skip if same name as built-in (already listed)
    [[ -d "$SCRIPT_DIR/themes/$name" ]] && continue
    if [[ "$name" == "$current" ]]; then
      echo "  * $name (active)"
    else
      echo "    $name"
    fi
  done
}

theme_set() {
  local name="$1"
  local theme_dir
  theme_dir=$(get_theme_dir "$name")

  if [[ ! -f "$theme_dir/messages.json" ]]; then
    echo "Theme '$name' not found."
    echo "Run: claude-notify.sh --theme list"
    return 1
  fi

  mkdir -p "$CONFIG_DIR"
  echo "{\"theme\":\"$name\"}" > "$CONFIG_FILE"
  echo "Theme set to '$name'."
}

# ── Setup / Uninstall ────────────────────────────────
# settings.json is edited with Python's json module: reliable, and it keeps
# every hook that isn't ours.

HOOK_EVENTS=("Stop" "StopFailure")
SETTINGS_PATH="$HOME/.claude/settings.json"

find_python() {
  local py
  for py in python3 python; do
    # Skip the Windows Store stub, which exists but cannot run code
    if command -v "$py" &>/dev/null && "$py" -c "" &>/dev/null; then
      echo "$py"
      return
    fi
  done
}

# Remove every claude-notify hook, then (if a command is given) register it
# for HOOK_EVENTS. Usage: update_settings [command]
update_settings() {
  local py
  py=$(find_python)
  if [[ -z "$py" ]]; then
    echo "[error] Python not found. Edit $SETTINGS_PATH by hand:" >&2
    echo "        register \"${1:-}\" for: ${HOOK_EVENTS[*]}" >&2
    return 1
  fi

  mkdir -p "$(dirname "$SETTINGS_PATH")"
  [[ -f "$SETTINGS_PATH" ]] || echo '{}' > "$SETTINGS_PATH"

  CN_SETTINGS="$SETTINGS_PATH" CN_COMMAND="${1:-}" CN_EVENTS="${HOOK_EVENTS[*]}" "$py" -c '
import json, os
path = os.environ["CN_SETTINGS"]
with open(path, encoding="utf-8") as f:
    s = json.load(f)
hooks = s.setdefault("hooks", {})
for event in list(hooks):
    hooks[event] = [h for h in hooks[event] if "claude-notify" not in json.dumps(h)]
    if not hooks[event]:
        del hooks[event]
command = os.environ["CN_COMMAND"]
if command:
    for event in os.environ["CN_EVENTS"].split():
        hooks.setdefault(event, []).append(
            {"hooks": [{"type": "command", "command": command, "async": True}]})
if not hooks:
    del s["hooks"]
with open(path, "w", encoding="utf-8") as f:
    json.dump(s, f, indent=2, ensure_ascii=False)
    f.write("\n")
'
}

setup() {
  mkdir -p "$CONFIG_DIR"

  local script_path
  script_path="$SCRIPT_DIR/$(basename "$0")"

  update_settings "bash \"$script_path\"" || return 1

  echo "[setup] Hooks registered for: ${HOOK_EVENTS[*]}"
  echo "[setup] Theme directory: $CONFIG_DIR/themes/"
  echo "[setup] Done! Run 'bash \"$script_path\" --test' to see a notification."
}

uninstall() {
  if [[ -f "$SETTINGS_PATH" ]]; then
    update_settings "" || return 1
    echo "[uninstall] Hooks removed from $SETTINGS_PATH"
  fi

  case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*|*_NT*)
      CN_APP_ID="$WINDOWS_APP_ID" powershell.exe -NoProfile -Command \
        'Remove-Item -Path "HKCU:\Software\Classes\AppUserModelId\$env:CN_APP_ID" -Recurse -ErrorAction SilentlyContinue' \
        2>/dev/null || true
      ;;
  esac

  if [[ -d "$CONFIG_DIR" ]]; then
    rm -rf "$CONFIG_DIR"
    echo "[uninstall] Removed $CONFIG_DIR (including custom themes)"
  fi

  echo "[uninstall] Done! Claude Notify has been uninstalled."
}

# ── Main ─────────────────────────────────────────────

case "${1:-}" in
  --setup)     setup ;;
  --uninstall) uninstall ;;
  --test)
    case "${2:-}" in
      fail) echo '{"hook_event_name":"StopFailure","error":"rate_limit","cwd":"'"$PWD"'"}' | handle_event ;;
      *)    echo '{"hook_event_name":"Stop","cwd":"'"$PWD"'"}' | handle_event ;;
    esac
    ;;
  --theme)
    case "${2:-}" in
      list|"") theme_list ;;
      *)       theme_set "$2" ;;
    esac
    ;;
  *)        handle_event ;;
esac
