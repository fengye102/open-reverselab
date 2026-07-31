@echo off
setlocal
set "VENV=%~dp0..\common\venvs\reverse_py312"
if not exist "%VENV%\Scripts\python.exe" (
  echo Reverse Python environment is not installed under "%VENV%".
  exit /b 1
)
set "PATH=%VENV%\Scripts;%PATH%"
"%VENV%\Scripts\python.exe" %*
