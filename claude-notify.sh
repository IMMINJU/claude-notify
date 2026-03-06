#!/usr/bin/env bash
# Claude Notify — Native desktop notifications for Claude Code
# https://github.com/IMMINJU/claude-notify

set -euo pipefail

CONFIG_DIR="$HOME/.claude-notify"
SESSIONS_FILE="$CONFIG_DIR/sessions.json"
CONFIG_FILE="$CONFIG_DIR/config.json"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# ── JSON helpers (no jq dependency) ──────────────────

json_get() {
  # Extract a simple string value from JSON by key
  # Usage: json_get "$json" "key"
  local json="$1" key="$2"
  echo "$json" | grep -o "\"$key\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" | head -1 | sed "s/\"$key\"[[:space:]]*:[[:space:]]*\"//;s/\"$//"
}

json_get_bool() {
  local json="$1" key="$2"
  echo "$json" | grep -o "\"$key\"[[:space:]]*:[[:space:]]*[a-z]*" | head -1 | sed "s/\"$key\"[[:space:]]*:[[:space:]]*//"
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
  local messages
  messages=$(cat "$theme_dir/messages.json")
  # Extract nested value: messages[event_key][field]
  local block
  block=$(echo "$messages" | grep -A2 "\"$event_key\"" | grep "\"$field\"" | head -1)
  echo "$block" | sed 's/.*"'"$field"'"[[:space:]]*:[[:space:]]*"//;s/"[[:space:]]*,\?$//'
}

get_icon() {
  local theme_dir="$1"
  if [[ -f "$theme_dir/icon.png" ]]; then
    echo "$theme_dir/icon.png"
  elif [[ -f "$SCRIPT_DIR/themes/default/icon.png" ]]; then
    echo "$SCRIPT_DIR/themes/default/icon.png"
  fi
}

# ── Session Tracking ─────────────────────────────────

LABELS="ABCDEFGHIJKLMNOPQRSTUVWXYZ"

session_label() {
  local session_id="$1"
  mkdir -p "$CONFIG_DIR"

  # Initialize sessions file
  if [[ ! -f "$SESSIONS_FILE" ]]; then
    echo "{}" > "$SESSIONS_FILE"
  fi

  local sessions
  sessions=$(cat "$SESSIONS_FILE")

  # Check if session already exists
  local existing
  existing=$(json_get "$sessions" "$session_id")

  if [[ -z "$existing" ]]; then
    # Count existing sessions
    local count
    count=$(echo "$sessions" | grep -o '"[^"]*"[[:space:]]*:[[:space:]]*"[A-Z]"' | wc -l | tr -d ' ')
    local label="${LABELS:$count:1}"
    label="${label:-A}"

    # Add to sessions (simple append)
    if [[ "$sessions" == "{}" ]]; then
      echo "{\"$session_id\":\"$label\"}" > "$SESSIONS_FILE"
    else
      echo "$sessions" | sed "s/}$/,\"$session_id\":\"$label\"}/" > "$SESSIONS_FILE"
    fi
    existing="$label"
  fi

  # Only show label if multiple sessions
  local session_count
  session_count=$(grep -o '"[A-Z]"' "$SESSIONS_FILE" | wc -l | tr -d ' ')
  if [[ "$session_count" -le 1 ]]; then
    echo ""
  else
    echo "$existing"
  fi
}

# ── Notification (platform-specific) ─────────────────

show_notification() {
  local title="$1" body="$2" icon="${3:-}"

  case "$(uname -s)" in
    Darwin)
      osascript -e "display notification \"$body\" with title \"$title\"" 2>/dev/null
      ;;
    Linux)
      if [[ -n "$icon" && -f "$icon" ]]; then
        notify-send -i "$icon" "$title" "$body" 2>/dev/null
      else
        notify-send "$title" "$body" 2>/dev/null
      fi
      ;;
    MINGW*|MSYS*|CYGWIN*|*_NT*)
      powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "
        [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
        [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom, ContentType = WindowsRuntime] | Out-Null
        \$xml = New-Object Windows.Data.Xml.Dom.XmlDocument
        \$template = @\"
<toast>
  <visual>
    <binding template=\"ToastGeneric\">
      $(if [[ -n "$icon" && -f "$icon" ]]; then echo "<image placement=\"appLogoOverride\" hint-crop=\"circle\" src=\"$(cygpath -w "$icon" 2>/dev/null || echo "$icon")\"/>"; fi)
      <text>$title</text>
      <text>$body</text>
    </binding>
  </visual>
  <audio src=\"ms-winsoundevent:Notification.Default\"/>
</toast>
\"@
        \$xml.LoadXml(\$template)
        \$appId = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
        \$toast = [Windows.UI.Notifications.ToastNotification]::new(\$xml)
        [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier(\$appId).Show(\$toast)
      " 2>/dev/null
      ;;
  esac
}

# ── Event Classification ─────────────────────────────

handle_event() {
  local input
  input=$(cat)

  [[ -z "$input" ]] && return

  local hook_event session_id
  hook_event=$(json_get "$input" "hook_event_name")
  session_id=$(json_get "$input" "session_id")
  session_id="${session_id:-unknown}"

  # Only notify for events that matter
  local event_key=""
  case "$hook_event" in
    Stop)              event_key="stop" ;;
    Notification)      event_key="notification" ;;
    TaskCompleted)     event_key="task_completed" ;;
    PermissionRequest) event_key="permission_request" ;;
    *) return ;;
  esac

  # Load theme
  local theme_name theme_dir
  theme_name=$(load_theme_name)
  theme_dir=$(get_theme_dir "$theme_name")

  # Get message from theme
  local title body
  title=$(get_message "$theme_dir" "$event_key" "title")
  body=$(get_message "$theme_dir" "$event_key" "body")

  # Replace placeholders
  if [[ "$hook_event" == "Notification" ]]; then
    local message
    message=$(json_get "$input" "message")
    message="${message:-Notification from Claude}"
    body="${body/\{message\}/$message}"
  elif [[ "$hook_event" == "PermissionRequest" ]]; then
    local tool
    tool=$(json_get "$input" "tool_name")
    tool="${tool:-a tool}"
    body="${body/\{tool\}/$tool}"
  fi

  # Session label
  local label
  label=$(session_label "$session_id")
  if [[ -n "$label" ]]; then
    title="[$label] $title"
  fi

  # Get icon
  local icon
  icon=$(get_icon "$theme_dir")

  show_notification "$title" "$body" "$icon"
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

# ── Setup ────────────────────────────────────────────

setup() {
  mkdir -p "$CONFIG_DIR"

  local script_path
  script_path="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"

  local settings_path="$HOME/.claude/settings.json"
  mkdir -p "$(dirname "$settings_path")"

  # Read or create settings
  local settings
  if [[ -f "$settings_path" ]]; then
    settings=$(cat "$settings_path")
  else
    settings='{}'
  fi

  local hook_events=("Stop" "Notification" "TaskCompleted" "PermissionRequest")
  local command="bash $script_path"

  for event in "${hook_events[@]}"; do
    # Check if already registered
    if echo "$settings" | grep -q "claude-notify"; then
      if echo "$settings" | grep -A5 "\"$event\"" | grep -q "claude-notify"; then
        continue
      fi
    fi

    local hook_entry="{\"matcher\":\"\",\"hooks\":[{\"type\":\"command\",\"command\":\"$command\"}]}"

    # Add hook using python for reliable JSON manipulation
    if command -v python3 &>/dev/null; then
      settings=$(python3 -c "
import json, sys
s = json.loads(sys.stdin.read())
s.setdefault('hooks', {}).setdefault('$event', []).append($hook_entry)
print(json.dumps(s, indent=2))
" <<< "$settings")
    elif command -v python &>/dev/null; then
      settings=$(python -c "
import json, sys
s = json.loads(sys.stdin.read())
s.setdefault('hooks', {}).setdefault('$event', []).append($hook_entry)
print(json.dumps(s, indent=2))
" <<< "$settings")
    fi
  done

  echo "$settings" > "$settings_path"

  echo "[setup] Hooks registered for: ${hook_events[*]}"
  echo "[setup] Theme directory: $CONFIG_DIR/themes/"
  echo "[setup] Done! Claude Notify is ready."
}

# ── Uninstall ────────────────────────────────────────

uninstall() {
  local settings_path="$HOME/.claude/settings.json"

  if [[ -f "$settings_path" ]]; then
    if command -v python3 &>/dev/null || command -v python &>/dev/null; then
      local py
      py=$(command -v python3 || command -v python)
      local updated
      updated=$($py -c "
import json, sys
s = json.loads(sys.stdin.read())
hooks = s.get('hooks', {})
for event in list(hooks.keys()):
    hooks[event] = [h for h in hooks[event] if 'claude-notify' not in json.dumps(h)]
    if not hooks[event]:
        del hooks[event]
print(json.dumps(s, indent=2))
" < "$settings_path")
      echo "$updated" > "$settings_path"
      echo "[uninstall] Hooks removed from settings.json"
    else
      echo "[uninstall] Python not found — please manually remove claude-notify entries from $settings_path"
    fi
  fi

  if [[ -d "$CONFIG_DIR" ]]; then
    rm -rf "$CONFIG_DIR"
    echo "[uninstall] Removed $CONFIG_DIR"
  fi

  echo "[uninstall] Done! Claude Notify has been uninstalled."
}

# ── Main ─────────────────────────────────────────────

case "${1:-}" in
  --setup)     setup ;;
  --uninstall) uninstall ;;
  --test)      echo '{"hook_event_name":"Stop","session_id":"test"}' | handle_event ;;
  --theme)
    case "${2:-}" in
      list|"") theme_list ;;
      *)       theme_set "$2" ;;
    esac
    ;;
  *)        handle_event ;;
esac
