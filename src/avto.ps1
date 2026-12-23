# avto - bir tugmada xizmat: xavfsiz qadamlar ketma-ket, oxirida hisobot
Header 'BIR TUGMADA XIZMAT'
Write-Host 'Ketma-ket bajariladi:'
Write-Host '   - tiklash nuqtasi yaratiladi'
Write-Host '   - 2 kundan eski vaqtinchalik (temp) fayllar tozalanadi'
Write-Host '   - soat internet bilan to''g''rilanadi, DNS kesh tozalanadi'
Write-Host '   - disk sog''ligi, joy, drayver, internet va avtozagruzka tekshiriladi'
Write-Host "Shaxsiy fayllar, dasturlar va Korzinaga tegilmaydi." -ForegroundColor DarkGray
if (-not (Require-Admin)) { Pause-Enter; exit 0 }
if (-not (Ask-YesNo 'Boshlaymizmi?')) { exit 0 }
$R = New-Object System.Collections.Generic.List[string]
function Say([string]$state, [string]$t) {
    $col = @{ OK = 'Green'; DIQQAT = 'Yellow'; XATO = 'Red' }[$state]
    Write-Host ('  [{0,-6}] {1}' -f $state, $t) -ForegroundColor $col
    $R.Add(('[{0,-6}] {1}' -f $state, $t)); Write-Log "AVTO $state $t"
}
Write-Host ''; Write-Host '[1/5] Tiklash nuqtasi' -ForegroundColor Cyan
New-RestorePoint

Write-Host '[2/5] Temp tozalash' -ForegroundColor Cyan
$b = Get-FreeBytes $env:SystemDrive; $lim = (Get-Date).AddDays(-2)
foreach ($t in @($env:TEMP, "$env:SystemRoot\Temp")) {
    Get-ChildItem -LiteralPath $t -Recurse -Force -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer -and $_.LastWriteTime -lt $lim } | Remove-Item -Force -ErrorAction SilentlyContinue
}
Say 'OK' ("Temp tozalandi, bo'shadi: " + (Fmt-Size ([math]::Max(0, (Get-FreeBytes $env:SystemDrive) - $b))))

Write-Host '[3/5] Soat va DNS' -ForegroundColor Cyan
Set-Service -Name w32time -StartupType Automatic -ErrorAction SilentlyContinue
Start-Service -Name w32time -ErrorAction SilentlyContinue
& w32tm.exe /resync /force 2>$null | Out-Null
if ($LASTEXITCODE -eq 0) { Say 'OK' ("Soat to'g'rilandi: " + (Get-Date -Format 'yyyy-MM-dd HH:mm')) } else { Say 'DIQQAT' "Soat to'g'rilanmadi (internet yo'q bo'lishi mumkin)" }
& ipconfig.exe /flushdns | Out-Null

Write-Host '[4/5] Tekshiruv' -ForegroundColor Cyan
foreach ($d in @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue)) {
    if (-not $d.Size) { continue }
    $pc = [int](100 * $d.FreeSpace / $d.Size)
    Say $(if ($pc -lt 10) { 'DIQQAT' } else { 'OK' }) ("{0} bo'sh joy {1} ({2}%)" -f $d.DeviceID, (Fmt-Size $d.FreeSpace), $pc)
}
$sm = $null; try { $sm = @(Get-CimInstance -Namespace root\wmi -ClassName MSStorageDriver_FailurePredictStatus -ErrorAction Stop) } catch {}
if (-not $sm) { Say 'DIQQAT' "Disk sog'lig'ini o'qib bo'lmadi (3-band bilan ko'ring)" }
elseif (@($sm | Where-Object { $_.PredictFailure }).Count) { Say 'XATO' "DISK BUZILISHI MUMKIN! Fayllarni darhol boshqa joyga nusxalang" }
else { Say 'OK' 'Disk (SMART) xavf belgisi bermayapti' }
$bad = @(Get-CimInstance Win32_PnPEntity -ErrorAction SilentlyContinue | Where-Object { $_.ConfigManagerErrorCode -and $_.ConfigManagerErrorCode -notin 0, 22, 45 })
if ($bad.Count) { Say 'DIQQAT' ("Muammoli qurilma: {0} ta ({1}). 3-band" -f $bad.Count, (Cut (($bad | ForEach-Object { $_.Name }) -join ', ') 60)) } else { Say 'OK' 'Hamma drayver joyida' }
$net = $false; try { $w = [Net.WebRequest]::Create('http://www.msftconnecttest.com/connecttest.txt'); $w.Timeout = 6000; $w.GetResponse().Close(); $net = $true } catch {}
if ($net) { Say 'OK' 'Internet ishlayapti' } else { Say 'DIQQAT' "Internet yo'q. 6-band" }
$st = @(Get-CimInstance Win32_StartupCommand -ErrorAction SilentlyContinue)
Say $(if ($st.Count -gt 12) { 'DIQQAT' } else { 'OK' }) ("Avtozagruzkada {0} ta dastur" -f $st.Count)
foreach ($x in $st) { if ([string]$x.Command -match '(?i)wscript|cscript|mshta|\.vbs|\.jse?\b') { Say 'XATO' ('Shubhali avtozagruzka: ' + (Cut $x.Command 70)) } }
$os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
if ($os) { Say $(if ($os.TotalVisibleMemorySize -lt 3900000) { 'DIQQAT' } else { 'OK' }) ('RAM: ' + (Fmt-Size ([double]$os.TotalVisibleMemorySize * 1KB))) }

Write-Host '[5/5] Hisobot' -ForegroundColor Cyan
$f = Join-Path (Get-UstaDir 'reports') ('{0}_xizmat_{1}.txt' -f $PcTag, (Get-Date -Format 'yyyyMMdd_HHmm'))
Set-Content -LiteralPath $f -Value (@("USTA xizmat hisoboti  $env:COMPUTERNAME  $(Get-Date -Format 'yyyy-MM-dd HH:mm')", '') + $R.ToArray()) -Encoding UTF8
Write-Host "  $f" -ForegroundColor Green
if (Ask-YesNo 'Hisobotni ochaymi?') { Start-Process notepad.exe -ArgumentList ('"' + $f + '"') }
exit 0
