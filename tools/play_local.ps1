# Opens a host window and a client window side by side on this PC.
# Usage: tools\play_local.ps1            (add -Bot to make both auto-play)
param([switch]$Bot)
$godot = if ($env:GODOT_GUI) { $env:GODOT_GUI } else { "C:\Tools\Godot\Godot_v4.7.2-stable_win64.exe" }
$root = Split-Path $PSScriptRoot -Parent
$extra = if ($Bot) { " --bot" } else { "" }
Start-Process $godot -ArgumentList "--path `"$root`" --position 0,40 --resolution 960x540 -- --host$extra"
Start-Sleep -Seconds 2
Start-Process $godot -ArgumentList "--path `"$root`" --position 970,40 --resolution 960x540 -- --join 127.0.0.1$extra"
