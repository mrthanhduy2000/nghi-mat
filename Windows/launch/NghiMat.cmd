@echo off
setlocal
chcp 65001 >nul
if "%~1"=="" (
 echo install ^| settings ^| test ^| loop-test ^| status ^| diagnose ^| log ^| stop ^| start ^| uninstall
 exit /b 1
)
set "id=%RANDOM%%RANDOM%%RANDOM%"
set "reply=%TEMP%\NghiMat-%id%.txt"
"%~dp0NghiMat.exe" "%~1" --reply "%id%"
set "code=%errorlevel%"
if exist "%reply%" (
 type "%reply%"
 del /q "%reply%"
)
exit /b %code%
