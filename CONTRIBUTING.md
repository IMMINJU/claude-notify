# Contributing to Claude Notify

Thanks for your interest! Here's how you can help.

## Creating a Theme

This is the easiest way to contribute — no code knowledge needed.

### 1. Create your theme folder

```
themes/your-theme/
  icon.png          # 128x128 notification icon
  messages.json     # notification messages
```

### 2. Make your icon

Any 128x128 PNG works. Ideas:
- Your pet's photo (cat, dog, hamster...)
- A character or mascot
- A pixel art icon
- An AI-generated image

### 3. Write your messages

Copy this template and customize the text:

```json
{
  "stop": {
    "title": "✅ Done!",
    "body": "Task finished."
  },
  "stop_failure": {
    "title": "⚠️ Stopped!",
    "body": "API error: {error}"
  }
}
```

**Rules:**
- `stop` is shown when Claude finishes a task, `stop_failure` when a task stops on an API error
- `{error}` in `stop_failure.body` gets replaced with the error type (e.g., `rate_limit`)
- Don't use `"` inside titles and bodies (the parser is plain bash, no jq)
- Emojis in titles are encouraged
- Keep body text short — it needs to fit in a toast notification

### 4. Test locally

```bash
# Set your theme
echo '{"theme":"your-theme"}' > ~/.claude-notify/config.json

# Copy to user themes dir
cp -r themes/your-theme ~/.claude-notify/themes/

# Test it
bash claude-notify.sh --test
bash claude-notify.sh --test fail
```

### 5. Submit a PR

```
themes/your-theme/
  icon.png
  messages.json
```

That's it. New themes work automatically — no code changes needed.

## Theme Ideas

- **Dog** — "Woof! Task complete! 🐕"
- **Pirate** — "Arr! The task be done, captain! 🏴‍☠️"
- **Robot** — "TASK.COMPLETE. AWAITING.NEXT.COMMAND. 🤖"
- **Korean** — "✅ 작업 완료! Claude가 작업을 끝냈어요."
- **Chill** — "yo task's done 😎"
- Your pet, your character, your language — anything goes!

## Code Contributions

### Prerequisites

- Bash (Git Bash on Windows)
- Python 3 (only `--setup` / `--uninstall` use it)

### Testing

```bash
# Test a notification
bash claude-notify.sh --test
bash claude-notify.sh --test fail

# Feed a hook payload directly
echo '{"hook_event_name":"StopFailure","error":"rate_limit","cwd":"/home/me/my-app"}' | bash claude-notify.sh

# Test with a specific theme
bash claude-notify.sh --theme cat
bash claude-notify.sh --test
```

### Project Structure

```
claude-notify.sh     # Everything — single file
themes/              # Built-in themes
  default/
    icon.png
    messages.json
  cat/
    icon.png
    messages.json
```

The code is intentionally kept in a single file. For a project this size, splitting into modules would add complexity without benefit.

## Guidelines

- Keep it simple — this is a small focused tool
- Test on your platform before submitting
- Themes should be fun and expressive
