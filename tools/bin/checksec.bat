@echo off
setlocal
set "TOOL=%~dp0..\common\venvs\reverse_py312\Scripts\checksec.exe"
if not exist "%TOOL%" (
  echo checksec is not installed at common\venvs\reverse_py312\Scripts\checksec.exe.
  exit /b 1
)
"%TOOL%" %*