@echo off
REM FBEXAI-AD: finds the ADNI files, checks them, and runs everything without questions.
REM Run it again at any time; it continues where it stopped.
cd /d "%~dp0"
title FBEXAI-AD full run - keep this window open
set PYTHONUTF8=1
set "PY=.venv312\Scripts\python.exe"
set "SYS=py"
>run_log.txt echo %date% %time% window opened
if not exist .venv312\installed.txt (
  >>run_log.txt echo not installed
  echo Double-click START_HERE.bat first.
  pause
  exit /b 1
)
"%PY%" -c "import dcm2niix" >nul 2>&1 && goto run
echo Installing the DICOM converter. This takes about a minute ...
py --version >nul 2>&1 || set "SYS=python"
%SYS% -m uv pip install --python "%PY%" dcm2niix >> run_log.txt 2>&1 && goto run
>>run_log.txt echo uv failed, trying pip
"%PY%" -m ensurepip >> run_log.txt 2>&1
"%PY%" -m pip install dcm2niix >> run_log.txt 2>&1
:run
set TRY=0
:again
set /a TRY+=1
>>run_log.txt echo %date% %time% starting the program, attempt %TRY%
"%PY%" tools\start.py --yes %* 2> run_errors.txt
set CODE=%errorlevel%
>>run_log.txt echo %date% %time% program ended with code %CODE%
type run_errors.txt
if "%CODE%"=="0" goto end
copy /y run_errors.txt run_errors_%TRY%.txt >nul
if %TRY% geq 5 goto end
echo The program stopped. It restarts by itself in 60 seconds. Do not close this window.
ping -n 61 127.0.0.1 >nul
goto again
:end
echo.
pause
