@echo off
rem Opens a host window and a client window side by side. Double-click to run.
rem Add "bot" as an argument to make both windows auto-play.
set GODOT=C:\Tools\Godot\Godot_v4.7.2-stable_win64.exe
set ROOT=%~dp0..
set EXTRA=
if /i "%1"=="bot" set EXTRA= --bot
start "" "%GODOT%" --path "%ROOT%" --position 0,40 --resolution 960x540 -- --host%EXTRA%
ping -n 3 127.0.0.1 >nul
start "" "%GODOT%" --path "%ROOT%" --position 970,40 --resolution 960x540 -- --join 127.0.0.1%EXTRA%
