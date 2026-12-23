@echo off
setlocal EnableExtensions DisableDelayedExpansion
title USTA - kompyuter yordamchisi
set "USTA_BAT=%~f0"
set "USTA_HOME=%~dp0"
set "USTA_MOD=menu"
set "USTA_ARG="
set "USTA_BOOT=$t=[IO.File]::ReadAllText($env:USTA_BAT);$k='#'+'::MOD ';foreach($q in 'common',$env:USTA_MOD){$a=$t.IndexOf($k+$q+' ::#');if($a -lt 0){Write-Host 'USTA.bat fayli buzilgan. Qaytadan yuklab oling.' -ForegroundColor Red;Start-Sleep 8;exit 1};$a=$t.IndexOf([char]10,$a)+1;$b=$t.IndexOf($k,$a);. ([scriptblock]::Create($t.Substring($a,$b-$a)))}"
where powershell >nul 2>&1
if errorlevel 1 goto NOPS
powershell -NoProfile -Command "if($PSVersionTable.PSVersion.Major -lt 3){exit 1}"
if errorlevel 1 goto NOPS
fltmc >nul 2>&1
if not errorlevel 1 goto RUN
if "%~1"=="admin" goto RUN
echo.
echo   Administrator huquqi kerak. Chiqqan oynada "Yes" / "Da" ni bosing...
powershell -NoProfile -Command "try{Start-Process -FilePath $env:USTA_BAT -ArgumentList 'admin' -Verb RunAs -ErrorAction Stop;exit 0}catch{exit 1}"
if not errorlevel 1 exit /b 0
echo   Rad etildi. Cheklangan rejimda ochiladi - ayrim bo'limlar ishlamaydi.
:RUN
cd /d "%SystemRoot%\System32"
powershell -NoProfile -ExecutionPolicy Bypass -Command "%USTA_BOOT%" & exit /b
:NOPS
echo.
echo   Bu kompyuterda PowerShell 3 yoki yangisi yo'q.
echo   USTA Windows 8, 10 va 11 da ishlaydi.
echo   Windows 7 uchun avval Windows Management Framework 5.1 ni o'rnating.
echo.
pause
exit /b 1
