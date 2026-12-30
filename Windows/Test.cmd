@echo off
setlocal
cd /d "%~dp0"
if not exist Results mkdir Results
set "NGHIMAT_TEST_ID=0ca5c52e0cb64f828360bfb32df74a5c"
"Release\NghiMat.exe" verify Results
if errorlevel 1 exit /b 1
type Results\Tests.md
echo Integration: powershell -NoProfile -File integration.ps1
echo Live UI: powershell -NoProfile -File smoke.ps1
exit /b 0
