@echo off
REM FBEXAI-AD with Docker: no Python installation needed. Requires Docker Desktop (WSL2 backend).
REM   RUN_WITH_DOCKER.bat        run on ADNI
REM   RUN_WITH_DOCKER.bat test   quick check on synthetic data (no ADNI needed)
cd /d "%~dp0"
docker version >nul 2>&1 || (echo Docker Desktop is not running. Start Docker Desktop, wait until it says "running", then try again. & pause & exit /b 1)
echo Building the FBEXAI-AD container (first time about 10-15 minutes)...
docker build -t fbexai-ad . || (echo Build failed - copy the red error above. & pause & exit /b 1)
set GPU=--gpus all
docker run --rm --gpus all --entrypoint python fbexai-ad -c "import torch,sys; sys.exit(0 if torch.cuda.is_available() else 1)" >nul 2>&1 || (echo No GPU visible to Docker - running on the CPU, which is slower. & set GPU=)
if /i "%~1"=="test" (
  docker run --rm %GPU% --shm-size=4g -v "%cd%":/app fbexai-ad --config configs/synthetic.yaml --skip-data
  echo Test finished. If you see "All done" above, the setup works. & pause & exit /b 0
)
set /p ADNI=Folder that contains NIfTI\, idaSearch.csv and ADNIMERGE.csv (e.g. D:\ADNI): 
if not exist "%ADNI%\NIfTI\" (echo Missing folder "%ADNI%\NIfTI" & pause & exit /b 1)
if not exist "%ADNI%\idaSearch.csv" (echo Missing file "%ADNI%\idaSearch.csv" - rename the IDA collection CSV to this name. & pause & exit /b 1)
if not exist "%ADNI%\ADNIMERGE.csv" (echo Missing file "%ADNI%\ADNIMERGE.csv" & pause & exit /b 1)
docker run --rm %GPU% --shm-size=4g -v "%cd%":/app -v "%ADNI%":/data:ro fbexai-ad --nifti-dir /data/NIfTI --collection /data/idaSearch.csv --adnimerge /data/ADNIMERGE.csv
echo. & echo Finished. Recompile paper\main.tex - tables and numbers are filled in from paper\generated.
pause
