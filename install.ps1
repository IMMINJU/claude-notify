# Claude Notify installer for Windows
# Usage: irm https://raw.githubusercontent.com/IMMINJU/claude-notify/main/install.ps1 | iex

$ErrorActionPreference = "Stop"

$repo = "IMMINJU/claude-notify"
$branch = "main"
$baseUrl = "https://raw.githubusercontent.com/$repo/$branch"
$installDir = "$env:USERPROFILE\.claude-notify"

Write-Host "Installing Claude Notify..."

# Create directories
New-Item -ItemType Directory -Force -Path "$installDir\themes\default" | Out-Null
New-Item -ItemType Directory -Force -Path "$installDir\themes\cat" | Out-Null

# Download main script
Invoke-WebRequest -Uri "$baseUrl/claude-notify.sh" -OutFile "$installDir\claude-notify.sh"

# Download themes
foreach ($theme in @("default", "cat")) {
    Invoke-WebRequest -Uri "$baseUrl/themes/$theme/messages.json" -OutFile "$installDir\themes\$theme\messages.json"
    Invoke-WebRequest -Uri "$baseUrl/themes/$theme/icon.png" -OutFile "$installDir\themes\$theme\icon.png"
}

# Run setup via bash
$bash = Get-Command bash -ErrorAction SilentlyContinue
if ($bash) {
    & bash "$installDir\claude-notify.sh" --setup
} else {
    Write-Host "[warn] bash not found. Install Git Bash, then run: bash $installDir\claude-notify.sh --setup"
}

Write-Host ""
Write-Host "Installed to: $installDir"
Write-Host "Run 'bash $installDir\claude-notify.sh --theme list' to see themes."
