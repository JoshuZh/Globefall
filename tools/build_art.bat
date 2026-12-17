@echo off
rem Rebuilds all models from art_src\ with Blender and runs the art checks.
"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --factory-startup --python "%~dp0..\art_src\build_all.py"
set RESULT=%ERRORLEVEL%
if "%~1"=="" pause
exit /b %RESULT%
