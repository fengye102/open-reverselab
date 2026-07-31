@echo off
setlocal
set "TOOL=%~dp0..\common\msys64\ucrt64\bin\readelf.exe"
if not exist "%TOOL%" (
  echo readelf is not installed at common\msys64\ucrt64\bin\readelf.exe.
  exit /b 1
)
"%TOOL%" %*