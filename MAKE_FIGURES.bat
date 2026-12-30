@echo off
cd /d "%~dp0"
title FBEXAI-AD figures - keep this window open
set PYTHONUTF8=1
.venv312\Scripts\python.exe tools\make_figures.py 2> figures_errors.txt
type figures_errors.txt
echo.
pause
