@echo off
setlocal
set "TOOL=%~dp0..\common\msys64\usr\bin\file.exe"
if not exist "%TOOL%" (
  echo file is not installed at common\msys64\usr\bin\file.exe.
  exit /b 1
)
"%TOOL%" %*