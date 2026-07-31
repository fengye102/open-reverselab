@echo off
setlocal
set "TOOL=%~dp0..\common\msys64\usr\bin\make.exe"
if not exist "%TOOL%" (
  echo make is not installed at common\msys64\usr\bin\make.exe.
  exit /b 1
)
"%TOOL%" %*