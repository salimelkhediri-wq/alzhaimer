@echo off
cd /d "%~dp0"
title FBEXAI-AD check - keep this window open
set PYTHONUTF8=1
.venv312\Scripts\python.exe tools\diagnose.py 2> diagnosis_errors.txt
type diagnosis_errors.txt
echo.
pause
