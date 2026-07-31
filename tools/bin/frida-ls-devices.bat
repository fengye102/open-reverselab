@echo off
setlocal
set "TOOL=%~dp0..\common\venvs\reverse_py312\Scripts\frida-ls-devices.exe"
if not exist "%TOOL%" (
  echo frida-ls-devices is not installed in the ReverseLab Python environment.
  exit /b 1
)
"%TOOL%" %*
