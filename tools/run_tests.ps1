# Runs the headless test suite. Set $env:GODOT to override the Godot console exe.
$godot = if ($env:GODOT) { $env:GODOT } else { "C:\Tools\Godot\Godot_v4.7.2-stable_win64_console.exe" }
$root = Split-Path $PSScriptRoot -Parent
& $godot --headless --path $root --import | Out-Null
& $godot --headless --path $root -s res://tests/run_tests.gd
exit $LASTEXITCODE
