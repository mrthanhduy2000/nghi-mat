@echo off
setlocal
cd /d "%~dp0"
set "DOTNET_CLI_HOME=%CD%\.cli"
set DOTNET_CLI_TELEMETRY_OPTOUT=1
set DOTNET_GENERATE_ASPNET_CERTIFICATE=false
set "SDK=dotnet"
if exist "sdk\dotnet.exe" set "SDK=%CD%\sdk\dotnet.exe"
"%SDK%" clean src -c Release || exit /b 1
"%SDK%" publish src -c Release -r win-x64 --self-contained true -o Release || exit /b 1
copy /Y "launch\*.cmd" "Release\" >nul || exit /b 1
copy /Y "README.md" "Release\README.txt" >nul || exit /b 1
call Test.cmd
if errorlevel 1 exit /b 1
copy /Y "Huong-dan.html" "Release\Huong-dan.html" >nul || exit /b 1
copy /Y "Lich-su.html" "Release\Lich-su.html" >nul || exit /b 1
exit /b 0
