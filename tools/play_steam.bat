@echo off
rem Hosts a Steam lobby (App ID 480, Steam must be running). Press F6 in game to invite friends.
rem A friend on another PC accepts the invite or picks Join Game in the friends list.
set GODOT=C:\Tools\Godot\Godot_v4.7.2-stable_win64.exe
set ROOT=%~dp0..
start "" "%GODOT%" --path "%ROOT%" -- --steam-host
