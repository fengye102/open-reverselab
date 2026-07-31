@echo off
setlocal
set "JADX_HOME=%~dp0..\android\jadx"
"%JADX_HOME%\jre\bin\java.exe" -cp "%JADX_HOME%\lib\*" jadx.cli.JadxCLI %*
exit /b %ERRORLEVEL%
