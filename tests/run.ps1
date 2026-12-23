# Haqiqiy Windows'da (GitHub Actions) tekshiruv
$ErrorActionPreference = 'Continue'
$root = Split-Path $PSScriptRoot -Parent; $fail = 0
function Check([bool]$ok, [string]$n) { if ($ok) { Write-Host "OK    $n" -ForegroundColor Green } else { Write-Host "XATO  $n" -ForegroundColor Red; $script:fail++ } }
foreach ($f in Get-ChildItem "$root\src\*.ps1") {
    $er = $null; [void][Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$er)
    Check ($er.Count -eq 0) "sintaksis $($f.Name) $($er | Select-Object -First 1)"
}
$w = Join-Path $env:TEMP "usta test"; Remove-Item $w -Recurse -Force -ErrorAction SilentlyContinue
$t = "$w\USTA & sinov"; New-Item -ItemType Directory $t -Force | Out-Null; Copy-Item "$root\dist\USTA.bat" $t
$bat = "$t\USTA.bat"
function Run([string]$mod, [string[]]$ans, [string]$arg = '') {
    $af = "$w\javob.txt"; Set-Content -LiteralPath $af -Value $ans -Encoding UTF8
    $env:T_BAT = $bat; $env:T_MOD = $mod; $env:T_ARG = $arg; $env:T_ANS = $af
    # Tashqi dastur xato oqimiga yozsa, tekshiruv to'xtab qolmasin
    $ErrorActionPreference = 'Continue'
    $o = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\harness.ps1" 2>&1 | Out-String
    $script:code = $LASTEXITCODE; $script:out = $o
    if ($script:code -ne 0 -or $o -match 'CategoryInfo|FullyQualifiedErrorId') { Write-Host $o }
}
$env:USTA_NOUPDATE = '1'
Run 'menu' @('0'); Check ($code -eq 0 -and $out -match 'TEZ YORDAM') 'bosh menyu'
foreach ($m in 'internet', 'printer', 'tezkor', 'tiklash', 'quvvat', 'zaxira', 'fleshka', 'tozalash', 'dasturlar', 'himoya', 'yangi-pc', 'test', 'masofa', 'tezlash', 'fayllar') {
    Run $m @('0'); Check ($code -eq 0 -and $out -notmatch 'FullyQualifiedErrorId') "menyu $m"
}
Run 'diag' @('0', '', '') 'Modullar'; Check ($code -eq 0 -and $out -match 'Natija:') 'qurilma tekshiruvi'
Run 'diag' @('', '') 'Pasport'; Check ($code -eq 0 -and $out -match 'Natija:') 'pasport'
Run 'avto' @('1', '0'); Check ($code -eq 0 -and $out -match '\[5/5\]' -and $out -notmatch 'FullyQualifiedErrorId') 'bir tugmada xizmat'
Set-Service SysMain -StartupType Automatic -ErrorAction SilentlyContinue
$mode = { (@(Get-CimInstance Win32_Service | Where-Object { $_.Name -in 'WSearch', 'SysMain' } | Sort-Object Name | ForEach-Object { $_.Name + '=' + $_.StartMode })) -join ' ' }
$m0 = & $mode; $q = @(Get-CimInstance Win32_Service | Where-Object { $_.Name -in 'WSearch', 'SysMain' -and $_.StartMode -ne 'Disabled' }).Count
$pl = (powercfg /getactivescheme) -join ''
Run 'tezlash' (@('1', '0', '1') + @('1') * $q + @('1', '', '0')); $m1 = & $mode
Check ($code -eq 0 -and ($q -eq 0 -or $m1 -ne $m0)) "tezlashtirish ($m0 -> $m1)"
Run 'tezlash' @('2', '', '0')
Check ($out -match 'Eski holat qaytarildi' -and (& $mode) -eq $m0 -and ((powercfg /getactivescheme) -join '') -eq $pl) 'eski holatga qaytarish'
# --- fayllar ---
$cy = [string][char]0x0422 + [char]0x045E + [char]0x0439; $s = "$w\manba"
New-Item -ItemType Directory "$s\$cy 1\ichki", "$s\b", "$s\AppData" -Force | Out-Null
$b = New-Object byte[] 300000; (New-Object Random 1).NextBytes($b)
[IO.File]::WriteAllBytes("$s\$cy 1\ichki\rasm.jpg", $b); [IO.File]::WriteAllBytes("$s\b\rasm.jpg", $b)
[IO.File]::WriteAllText("$s\b\sayt.js", 'x'); [IO.File]::WriteAllText("$s\b\Snap1.scr", 'FLscore'); [IO.File]::WriteAllText("$s\virus.vbs", 'x')
[IO.File]::WriteAllText("$s\b\bosh.txt", ''); [IO.File]::WriteAllText("$s\AppData\a.jpg", 'x'); [IO.File]::WriteAllText("$s\b\hujjat.txt", 'salom')
Run 'fayllar' @('1', $s, "$w\natija", '1', '0', '', '0')
$o = Get-ChildItem "$w\natija" -Directory | Select-Object -First 1; $z = "$($o.FullName)\Zip"
Check ($code -eq 0 -and $out -match 'TAYYOR') 'saralash tugadi'
Check (-not (Test-Path "$s\virus.vbs") -and (Test-Path "$s\b\sayt.js") -and (Test-Path "$s\b\Snap1.scr")) 'karantin faqat shubhalini oldi'
Check ((Test-Path "$s\b\rasm.jpg") -and (Test-Path "$s\$cy 1\ichki\rasm.jpg")) 'asl fayllar joyida'
$first = Get-ChildItem $z -Filter '01_Rasmlar*' | Sort-Object Name | Select-Object -First 1
$7 = @("$env:ProgramFiles\7-Zip\7z.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($7 -and $first) { $l = & $7 l -ba -sccUTF-8 $first.FullName; Check (@($l | Where-Object { $_ -match 'rasm\.jpg' }).Count -eq 2) 'arxivda ikkala rasm bor' }
Run 'fayllar' @('1', $s, "$w\natija", '', '0'); Check ($out -match '01_Rasmlar: tayyor') 'qayta ochilsa davom etadi'
Run 'fayllar' @('5', $z, '', '0'); Check ($out -match 'BUTUN' -and $out -notmatch 'BUZUQ') 'arxiv tekshiruvi (butun)'
$fs = [IO.File]::OpenWrite($first.FullName); $fs.Position = 5000; $fs.WriteByte(1); $fs.WriteByte(2); $fs.WriteByte(3); $fs.Close()
Run 'fayllar' @('5', $z, '', '0'); Check ($out -match 'BUZUQ') 'arxiv tekshiruvi (buzuqni topadi)'
Run 'fayllar' @('7', "$($o.FullName)\_KARANTIN", '999', '', '0'); Check (Test-Path "$s\virus.vbs") 'karantindan qaytdi'
Run 'fayllar' @('2', $s, "$w\chiroyli", '', '0'); Check ((Test-Path "$w\chiroyli\Rasmlar\rasm.jpg") -and (Test-Path "$w\chiroyli\Rasmlar\rasm_2.jpg")) 'bittadan papkaga saralash'
Run 'fayllar' @('8', $s, '1', '', '0'); Check (@(Get-ChildItem $s -Recurse -Filter 'rasm.jpg').Count -eq 1) 'takror topildi'
Run 'fayllar' @('7', "$s\_TAKROR", '999', '', '0'); Check (@(Get-ChildItem $s -Recurse -Filter 'rasm.jpg').Count -eq 2) 'takror qaytdi'
Run 'fayllar' @('6', $s, "$w\nusxa papka", '', '0'); Check (Test-Path "$w\nusxa papka\b\hujjat.txt") 'nusxalash'
Run 'fayllar' @('3', $s, "$w\oyin", '1', '', '0'); Check (@(Get-ChildItem "$w\oyin" -Filter '*.tayyor').Count -eq 1) "o'yin arxivi"
# --- bo'laklash 2 GB ---
$bf = "$w\katta\film 100%.mkv"; New-Item -ItemType Directory "$w\katta" | Out-Null
$fs = [IO.File]::Create($bf); $fs.Write($b, 0, $b.Length); $fs.SetLength(1950000000); $fs.Position = 1900000000; $fs.Write($b, 0, $b.Length); $fs.Close()
$h = (Get-FileHash -LiteralPath $bf).Hash
Run 'fayllar' @('4', "$w\katta", '1', '1', '', '0')
Check ((Test-Path -LiteralPath "$bf.002") -and -not (Test-Path -LiteralPath $bf)) "bo'laklandi, asl tekshirilib o'chdi"
cmd.exe /c "`"$bf`__BIRLASHTIRISH.bat`" < nul" | Out-Null
if (Test-Path -LiteralPath $bf) { Check ((Get-FileHash -LiteralPath $bf).Hash -eq $h) 'birlashtirilgani asl bilan bir xil' } else { Check $false 'birlashtirish' }
# --- launcher: haqiqiy cmd orqali, yo'lida bo'sh joy va & bor ---
$o2 = cmd.exe /c "echo 0| `"$bat`" admin" 2>&1 | Out-String
Check ($o2 -match 'TEZ YORDAM') 'USTA.bat ishga tushdi'
# --- internetga bog'liq sinovlar: yiqilsa faqat ogohlantiradi ---
function Warn([bool]$ok, [string]$n) { if ($ok) { Write-Host "OK    $n" -ForegroundColor Green } else { Write-Host "OGOH  $n"; Write-Host "::warning::$n"; Write-Host $script:out } }
Run 'dasturlar' @('2', '3', '', '0')
$rd = Get-ChildItem "$t\USTA_data\tools\portable\RustDesk" -Filter 'rustdesk-*.exe' -ErrorAction SilentlyContinue | Select-Object -First 1
Warn ([bool]$rd) "RustDesk yuklandi $($rd.Name)"
if ($rd) { Write-Host "      imzo: $((Get-AuthenticodeSignature $rd.FullName).Status)" }
choco install winrar -y --no-progress | Out-Null
if (Test-Path "$env:ProgramFiles\WinRAR\Rar.exe") {
    Rename-Item "$env:ProgramFiles\7-Zip" '7-Zip_x'
    Run 'fayllar' @('1', $s, "$w\natija_rar", '0', '', '0')
    $rz = (Get-ChildItem "$w\natija_rar" -Directory | Select-Object -First 1).FullName + '\Zip'
    $l = & "$env:ProgramFiles\WinRAR\Rar.exe" lb -r "$rz\01_Rasmlar.rar"
    Warn ($out -match 'TAYYOR' -and @($l | Where-Object { $_ -match 'rasm\.jpg' }).Count -eq 2) 'WinRAR bilan arxivlash'
    Run 'fayllar' @('5', $rz, '', '0'); Warn ($out -match 'BUTUN' -and $out -notmatch 'BUZUQ') 'WinRAR arxiv tekshiruvi'
    Rename-Item "$env:ProgramFiles\7-Zip_x" '7-Zip'
} else { $script:out = ''; Warn $false "WinRAR o'rnatilmadi, sinalmadi" }
$lv = $null; try { $lv = Invoke-RestMethod 'https://github.com/Abdulaziz0110/USTA/releases/latest/download/version.json' } catch {}
if ($lv) {
    if ($lv -is [string]) { $lv = $lv | ConvertFrom-Json }
    New-Item -ItemType Directory "$w\eski" | Out-Null
    [IO.File]::WriteAllText("$w\eski\USTA.bat", ([IO.File]::ReadAllText($bat) -replace '\$UstaVersion = \d+', '$UstaVersion = 1'))
    $env:USTA_NOUPDATE = ''
    $script:out = cmd.exe /c "echo 0| `"$w\eski\USTA.bat`" admin" 2>&1 | Out-String
    $env:USTA_NOUPDATE = '1'
    Warn ((Get-FileHash "$w\eski\USTA.bat").Hash -ieq $lv.sha256 -and (Test-Path "$w\eski\USTA.bat.old")) "o'zini yangilash (1 -> $($lv.version))"
}
if ($fail) { Write-Host "$fail ta xato" -ForegroundColor Red; exit 1 }
Write-Host 'HAMMASI OK' -ForegroundColor Green; exit 0
