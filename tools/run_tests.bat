@echo off
rem Runs the headless test suite. Double-click or run from a terminal.
set GODOT=C:\Tools\Godot\Godot_v4.7.2-stable_win64_console.exe
set ROOT=%~dp0..
"%GODOT%" --headless --path "%ROOT%" --import >nul 2>&1
"%GODOT%" --headless --path "%ROOT%" -s res://tests/run_tests.gd
set RESULT=%ERRORLEVEL%
if "%~1"=="" pause
exit /b %RESULT%
