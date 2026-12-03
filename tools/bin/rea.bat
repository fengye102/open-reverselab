@echo off
setlocal
set "ROOT=%~dp0..\.."
set "NODE=%ROOT%\.reverselab-local\node\v24.23.0\node.exe"
set "REA=%ROOT%\.reverselab-local\rea\node_modules\rea-agents\scripts\rea.mjs"
if not exist "%NODE%" (
  echo REA needs a portable Node 24.23.0 at .reverselab-local\node\v24.23.0\node.exe
  exit /b 1
)
if not exist "%REA%" (
  echo REA is not installed. Run: npm install --prefix .reverselab-local\rea rea-agents@7.0.0
  exit /b 1
)
"%NODE%" "%REA%" %*
exit /b %errorlevel%
