@echo off
setlocal
set "TOOL=%~dp0..\common\venvs\reverse_py312\Scripts\pwn.exe"
if not exist "%TOOL%" (
  echo pwn is not installed at common\venvs\reverse_py312\Scripts\pwn.exe.
  exit /b 1
)
"%TOOL%" %*