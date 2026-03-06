# Claude Notify

Desktop notifications for [Claude Code](https://docs.anthropic.com/en/docs/claude-code).

I built this because I kept missing Claude Code finishing tasks while working in other windows. Supports custom themes so you can make notifications your own.

<p>
  <img src="default-demo.png" width="360" alt="Default theme notification"/>
  <img src="cat-demo.png" width="360" alt="Cat theme notification"/>
</p>

![Platform](https://img.shields.io/badge/platform-Windows%20%7C%20macOS%20%7C%20Linux-blue)
![License](https://img.shields.io/badge/license-MIT-green)

## What it does

Sends a native notification when:

- Task finishes (`Stop`)
- Claude sends a notification (`Notification`)
- Permission prompt appears (`PermissionRequest`)
- Background task completes (`TaskCompleted`)

Other hook events are ignored.

## Install

**macOS / Linux:**

```bash
curl -fsSL https://raw.githubusercontent.com/IMMINJU/claude-notify/main/install.sh | sh
```

**Windows (PowerShell):**

```powershell
irm https://raw.githubusercontent.com/IMMINJU/claude-notify/main/install.ps1 | iex
```

Or clone and set up manually:

```bash
git clone https://github.com/IMMINJU/claude-notify.git
cd claude-notify
bash claude-notify.sh --setup
```

This registers hooks in `~/.claude/settings.json`.

## Themes

Two built-in themes: `default` and `cat`.

```bash
claude-notify.sh --theme list     # see available themes
claude-notify.sh --theme cat      # switch theme
```

### Custom themes

Create `~/.claude-notify/themes/your-theme/` with:

- `icon.png` — 128x128 notification icon
- `messages.json` — notification messages:

```json
{
  "stop": { "title": "Done!", "body": "Task finished." },
  "notification": { "title": "Hey!", "body": "{message}" },
  "task_completed": { "title": "Complete!", "body": "Background task done." },
  "permission_request": { "title": "Permission?", "body": "{tool} wants to run" }
}
```

`{message}` and `{tool}` are replaced with actual values at runtime.

## Multi-session

When multiple Claude Code sessions are running, notifications include a label (`[A]`, `[B]`, ...) to identify the session.

## How it works

```
Claude Code hook → stdin (JSON) → claude-notify.sh → native notification
```

| Platform | Method |
|----------|--------|
| Windows | PowerShell WinRT toast |
| macOS | `osascript` |
| Linux | `notify-send` |

## Requirements

Bash. Git Bash on Windows, any shell on macOS/Linux. No other dependencies.

## Uninstall

```bash
claude-notify.sh --uninstall
```

## Contributing

See [CONTRIBUTING.md](./CONTRIBUTING.md). Easiest way: add a theme — just `icon.png` + `messages.json`.

## License

MIT
