@echo off
setlocal
set "ENGINE=G:\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64.exe"
if not exist "%ENGINE%" (
    echo Open project.godot with Godot 4.8 to play SpaceRoge.
    pause
    exit /b 1
)
set "NEEDS_IMPORT="
if not exist "%~dp0.godot\imported\dive.ttf-*.fontdata" set "NEEDS_IMPORT=1"
for %%T in (menu battle boss) do if not exist "%~dp0.godot\imported\%%T.ogg-*.oggvorbisstr" set "NEEDS_IMPORT=1"
if defined NEEDS_IMPORT (
    "%ENGINE%" --headless --path "%~dp0." --import
    if errorlevel 1 exit /b 1
)
if /I "%~1"=="portrait" (
    start "" "%ENGINE%" --path "%~dp0." res://Portrait.tscn
) else (
    start "" "%ENGINE%" --path "%~dp0."
)
