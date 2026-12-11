# Claude Notify

Desktop notifications for [Claude Code](https://code.claude.com/docs) when a task finishes.

I built this because I kept missing Claude Code finishing tasks while working in other windows. Supports custom themes so you can make notifications your own.

<p>
  <img src="default-demo.png" width="360" alt="Default theme notification"/>
  <img src="cat-demo.png" width="360" alt="Cat theme notification"/>
</p>

![Platform](https://img.shields.io/badge/platform-Windows%20%7C%20macOS%20%7C%20Linux-blue)
![License](https://img.shields.io/badge/license-MIT-green)

## What it does

Sends a native notification when:

- Claude finishes a task (`Stop`)
- A task stops on an API error, such as a rate limit (`StopFailure`)

Each notification shows the project folder name, so you can tell parallel sessions apart. On Windows the toast header reads **Claude Code** with the theme icon, and the project name sits in the small line at the bottom.

Hooks run with `async: true`, so notifications never slow Claude down.

Permission prompts are not covered. If you need those, Claude Code's own `Notification` hook (matcher `permission_prompt`) is the place for it.

## Install

**macOS / Linux:**

```bash
curl -fsSL https://raw.githubusercontent.com/IMMINJU/claude-notify/main/install.sh | bash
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

This registers `Stop` and `StopFailure` hooks in `~/.claude/settings.json` (Python is used to edit the file safely). Your other hooks are left alone.

Updating from an older version: run the installer or `--setup` again. It removes the old `Notification`, `PermissionRequest` and `TaskCompleted` hooks.

Check that it works:

```bash
bash ~/.claude-notify/claude-notify.sh --test        # task finished
bash ~/.claude-notify/claude-notify.sh --test fail   # task stopped on an error
```

## Themes

Two built-in themes: `default` and `cat`.

```bash
claude-notify.sh --theme list     # see available themes
claude-notify.sh --theme cat      # switch theme
```

### Custom themes

Create `~/.claude-notify/themes/your-theme/` with:

- `icon.png` — square notification icon (128–256 px)
- `messages.json` — notification messages:

```json
{
  "stop": { "title": "Done!", "body": "Task finished." },
  "stop_failure": { "title": "Stopped!", "body": "API error: {error}" }
}
```

`{error}` is replaced with the error type (e.g. `rate_limit`). If a theme has no `stop_failure`, the default theme's message is used.

## How it works

```
Claude Code hook → stdin (JSON) → claude-notify.sh → native notification
```

| Platform | Method |
|----------|--------|
| Windows | PowerShell WinRT toast (silent), registered as "Claude Code" (`HKCU\Software\Classes\AppUserModelId\ClaudeNotify`) |
| macOS | `osascript` (project name as subtitle) |
| Linux | `notify-send -a "Claude Code"` |

## Requirements

- Bash (Git Bash on Windows)
- Python 3, for `--setup` and `--uninstall` only
- Linux: `notify-send` (libnotify)

## Uninstall

```bash
claude-notify.sh --uninstall
```

This removes the hooks, `~/.claude-notify` (including any custom themes in it) and, on Windows, the "Claude Code" notification registration.

## Contributing

See [CONTRIBUTING.md](./CONTRIBUTING.md). Easiest way: add a theme — just `icon.png` + `messages.json`.

## License

MIT
