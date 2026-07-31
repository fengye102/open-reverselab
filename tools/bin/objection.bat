@echo off
setlocal
set "TOOL=%~dp0..\common\venvs\reverse_py312\Scripts\objection.exe"
if not exist "%TOOL%" (
  echo objection is not installed at common\venvs\reverse_py312\Scripts\objection.exe.
  exit /b 1
)
"%TOOL%" %*