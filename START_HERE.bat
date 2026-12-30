@echo off
REM FBEXAI-AD: double-click this file. Run it again at any time; it continues where it stopped.
REM Uses its own Python 3.12 in .venv312, so your other Python versions are not changed.
cd /d "%~dp0"
title FBEXAI-AD
set PYTHONUTF8=1
set "PY=.venv312\Scripts\python.exe"
if exist .venv312\installed.txt goto run
echo Step 1: installing. First time only. Please wait and keep this window open.
set "SYS=py"
py --version >nul 2>&1 || set "SYS=python"
%SYS% -m pip install --user --quiet uv || goto fail
if not exist "%PY%" %SYS% -m uv venv --python 3.12 .venv312 || goto fail
%SYS% -m uv pip install --python "%PY%" --torch-backend=auto torch || goto fail
%SYS% -m uv pip install --python "%PY%" -r requirements.txt antspyx nilearn templateflow dcm2niix || goto fail
"%PY%" -m pytest -q tests || goto fail
echo ok> .venv312\installed.txt
:run
"%PY%" tools\start.py %*
echo.
pause
exit /b
:fail
echo.
echo Installation stopped. Read the messages above.
pause
exit /b 1
