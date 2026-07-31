@echo off
setlocal
for %%I in ("%~dp0..\..") do set "REVERSELAB_ROOT=%%~fI"
if defined REVERSELAB_GHIDRA_HOME (
  set "GHIDRA_USER_ROOT=%REVERSELAB_GHIDRA_HOME%"
) else if defined LOCALAPPDATA (
  set "GHIDRA_USER_ROOT=%LOCALAPPDATA%\ReverseLab\ghidra"
) else (
  set "GHIDRA_USER_ROOT=%USERPROFILE%\.reverselab\ghidra"
)
set "APPDATA=%GHIDRA_USER_ROOT%\appdata"
set "LOCALAPPDATA=%GHIDRA_USER_ROOT%\localappdata"
if not exist "%APPDATA%" mkdir "%APPDATA%"
if not exist "%LOCALAPPDATA%" mkdir "%LOCALAPPDATA%"
if not defined JAVA_HOME for /f "delims=" %%I in ('where java.exe 2^>nul') do if not defined JAVA_HOME call :set_java_home "%%I"
"%REVERSELAB_ROOT%\tools\common\ghidra_12.1.2_PUBLIC_20260605\ghidra_12.1.2_PUBLIC\support\analyzeHeadless.bat" %*
exit /b %errorlevel%

:set_java_home
for %%I in ("%~dp1..") do set "JAVA_HOME=%%~fI"
exit /b 0
