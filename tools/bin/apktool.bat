@echo off
java -jar -Xmx1024M -Duser.language=en -Dfile.encoding=UTF8 "%~dp0..\..\tools\android\apktool\apktool.jar" %*
