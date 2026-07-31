@echo off
setlocal
for /f "delims=" %%I in ('where git.exe 2^>nul') do if not defined GIT_EXE call :set_git_root "%%I"
if not defined GIT_ROOT (
  echo Git was not found; xxd cannot be resolved.
  exit /b 1
)
set "TOOL=%GIT_ROOT%\usr\bin\xxd.exe"
if not exist "%TOOL%" (
  echo xxd.exe was not found under the Git installation.
  exit /b 1
)
"%TOOL%" %*
exit /b %errorlevel%

:set_git_root
for %%J in ("%~dp1..") do set "GIT_ROOT=%%~fJ"
exit /b 0