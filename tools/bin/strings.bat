@echo off
setlocal
set "TOOL=%~dp0..\common\msys64\ucrt64\bin\strings.exe"
if not exist "%TOOL%" (
  echo strings is not installed at common\msys64\ucrt64\bin\strings.exe.
  exit /b 1
)
"%TOOL%" %*