# tezkor.ps1 - Kichik, tez-tez so'raladigan tuzatishlar.

function Sync-Time {
    Header 'Soat va vaqt zonasi'
    $tz = Get-TimeZone
    Write-Host ("Hozir: {0:yyyy-MM-dd HH:mm:ss}   Zona: {1} ({2})" -f (Get-Date), $tz.Id, $tz.DisplayName)
    if ($tz.Id -ne 'West Asia Standard Time' -and (Ask-YesNo "Zonani Toshkent (UTC+05:00) ga o'rnataymi?")) {
        try { Set-TimeZone -Id 'West Asia Standard Time' -ErrorAction Stop; Show-Result $true 'Zona: Toshkent' '' }
        catch { Show-Result $false '' $_.Exception.Message }
    }
    if (-not (Require-Admin)) { return }
    Set-Service -Name w32time -StartupType Automatic -ErrorAction SilentlyContinue
    Start-Service -Name w32time -ErrorAction SilentlyContinue
    & w32tm /config /syncfromflags:manual /manualpeerlist:"time.windows.com,0x9 pool.ntp.org,0x9" /update | Out-Host
    & w32tm /resync /force | Out-Host
    Write-Host ("Endi: {0:yyyy-MM-dd HH:mm:ss}" -f (Get-Date)) -ForegroundColor Green
    Write-Host "Agar har o'chirib-yoqishda soat orqaga ketsa: ona platadagi CMOS batareyka (CR2032) tugagan." -ForegroundColor DarkGray
    Write-Log 'TIME sync'
}

function Restart-Explorer {
    Write-Host 'Explorer (taskbar, papkalar) qayta ishga tushirilmoqda...'
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
    Show-Result $true 'Explorer qayta ishga tushdi' ''
}

function Reset-IconCache {
    Header 'Ikonka va eskiz (thumbnail) keshini tiklash'
    Write-Host "Ikonkalar oq/buzuq ko'rinsa yoki rasmlar eskizi chiqmasa yordam beradi. Ochiq papkalar yopiladi."
    if (-not (Ask-YesNo 'Davom etamizmi?')) { return }
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    $n = 0
    $files = @()
    $files += @(Get-Item -LiteralPath (Join-Path $env:LOCALAPPDATA 'IconCache.db') -Force -ErrorAction SilentlyContinue)
    $files += @(Get-ChildItem -LiteralPath (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Explorer') -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'iconcache_*.db' -or $_.Name -like 'thumbcache_*.db' })
    foreach ($f in $files) { try { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop; $n++ } catch {} }
    Start-Process explorer.exe
    Show-Result $true "$n ta kesh fayl o'chirildi. To'liq natija qayta yoqilgandan keyin." ''
    Write-Log "ICONCACHE $n"
}

$AdvKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'

function Toggle-Extensions {
    $cur = (Get-ItemProperty -Path $AdvKey -ErrorAction SilentlyContinue).HideFileExt
    $show = ($cur -ne 0)
    Set-ItemProperty -Path $AdvKey -Name HideFileExt -Value $(if ($show) { 0 } else { 1 })
    if ($show) {
        Set-ItemProperty -Path $AdvKey -Name Hidden -Value 1
        Show-Result $true "Fayl kengaytmalari (.exe, .pdf) va yashirin fayllar KO'RSATILADI" ''
    } else {
        Set-ItemProperty -Path $AdvKey -Name Hidden -Value 2
        Show-Result $true 'Kengaytmalar va yashirin fayllar yana YASHIRILDI' ''
    }
    Write-Host "Diqqat: 'rasm.jpg.exe' kabi viruslarni kengaytma ko'rinib tursa darrov sezasiz." -ForegroundColor DarkGray
    Restart-Explorer
}

function Add-Keyboard {
    Header "Klaviatura tili qo'shish"
    Write-Host "  1. Rus (ru-RU)"
    Write-Host "  2. O'zbek lotin (uz-Latn-UZ)"
    Write-Host "  3. O'zbek kirill (uz-Cyrl-UZ)"
    Write-Host '  4. Ingliz (en-US)'
    Write-Host '  5. Hozirgi tillar ro''yxati'
    $c = Read-Host 'Tanlang'
    $tag = switch ($c) { '1' { 'ru-RU' } '2' { 'uz-Latn-UZ' } '3' { 'uz-Cyrl-UZ' } '4' { 'en-US' } default { '' } }
    $l = Get-WinUserLanguageList
    if ($c -eq '5' -or -not $tag) { $l | ForEach-Object { Write-Host ("  {0,-12} {1}" -f $_.LanguageTag, $_.LocalizedName) }; return }
    if (@($l | Where-Object { $_.LanguageTag -eq $tag }).Count -gt 0) { Write-Host "  $tag allaqachon bor." -ForegroundColor Yellow; return }
    try { $l.Add($tag); Set-WinUserLanguageList -LanguageList $l -Force -ErrorAction Stop; Show-Result $true "$tag qo'shildi. Almashtirish: Win+Space yoki Alt+Shift" '' }
    catch { Show-Result $false '' $_.Exception.Message }
}

function Toggle-ClassicMenu {
    $k = 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}'
    if ((Get-WinBuild) -lt 22000) { Write-Host "Bu faqat Windows 11 uchun." -ForegroundColor Yellow; return }
    if (Test-Path $k) {
        Remove-Item -Path $k -Recurse -Force
        Show-Result $true "Windows 11 ning yangi o'ng tugma menyusi qaytarildi" ''
    } else {
        New-Item -Path "$k\InprocServer32" -Force | Out-Null
        Set-ItemProperty -Path "$k\InprocServer32" -Name '(default)' -Value ''
        Show-Result $true "Eski (to'liq) o'ng tugma menyusi yoqildi" ''
    }
    Restart-Explorer
}

function Show-ThisPc {
    $k = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel'
    if (-not (Test-Path $k)) { New-Item -Path $k -Force | Out-Null }
    foreach ($g in @('{20D04FE0-3AEA-1069-A2D8-08002B30309D}', '{59031a47-3f72-44a7-89c5-5595fe6b30ee}', '{645FF040-5081-101B-9F08-00AA002F954E}')) {
        Set-ItemProperty -Path $k -Name $g -Value 0 -Type DWord
    }
    Show-Result $true "Desktopga 'Bu kompyuter', foydalanuvchi papkasi va Korzina chiqarildi" ''
    Restart-Explorer
}

function Open-SysTool {
    Header 'Tizim oynalari'
    $t = @(
        @('Task Manager', 'taskmgr.exe', ''), @('Device Manager', 'devmgmt.msc', ''), @('Disk Management', 'diskmgmt.msc', ''),
        @('Services', 'services.msc', ''), @('Event Viewer', 'eventvwr.msc', ''), @('Control Panel', 'control.exe', ''),
        @('Programs and Features', 'appwiz.cpl', ''), @('Network Connections', 'ncpa.cpl', ''), @('System Configuration (msconfig)', 'msconfig.exe', ''),
        @('Ishonchlilik monitori (Reliability)', 'perfmon.exe', '/rel'), @('Sound', 'mmsys.cpl', ''), @('Power Options', 'powercfg.cpl', ''),
        @('Tizim xususiyatlari (kompyuter nomi, restore)', 'sysdm.cpl', ''), @('Registry Editor', 'regedit.exe', '')
    )
    for ($i = 0; $i -lt $t.Count; $i++) { Write-Host ('{0,3}. {1}' -f ($i + 1), $t[$i][0]) }
    $in = Read-Host 'Raqam (Enter = orqaga)'
    if (-not $in) { return }
    foreach ($n in (Parse-Selection $in $t.Count)) {
        $x = $t[$n - 1]
        try { if ($x[2]) { Start-Process $x[1] -ArgumentList $x[2] } else { Start-Process $x[1] } } catch { Write-Host ('  Ochilmadi: ' + $x[0]) -ForegroundColor Red }
    }
}

function Rename-Pc {
    if (-not (Require-Admin)) { return }
    Write-Host "Hozirgi nom: $env:COMPUTERNAME"
    $n = Read-Host "Yangi nom (faqat lotin harf, raqam, '-'; 15 belgigacha; Enter = bekor)"
    if (-not $n) { return }
    if ($n -notmatch '^[A-Za-z0-9-]{1,15}$') { Write-Host "Noto'g'ri nom." -ForegroundColor Red; return }
    try { Rename-Computer -NewName $n -Force -ErrorAction Stop; Show-Result $true "Nom $n bo'ladi (qayta yoqilgandan keyin)" '' }
    catch { Show-Result $false '' $_.Exception.Message }
}

while ($true) {
    Header 'TEZKOR TUZATISHLAR'
    Write-Host "  1. Soatni to'g'rilash va zona Toshkent (saytlar 'xavfsiz emas' desa)"
    Write-Host '  2. Explorer ni qayta ishga tushirish (taskbar/Start qotib qolsa)'
    Write-Host '  3. Ikonka va eskiz keshini tiklash'
    Write-Host "  4. Fayl kengaytmalari + yashirin fayllar: ko'rsatish / yashirish"
    Write-Host "  5. Klaviatura tili qo'shish (rus, o'zbek)"
    Write-Host "  6. Windows 11: eski o'ng tugma menyusi (yoqish / qaytarish)"
    Write-Host "  7. Desktopga 'Bu kompyuter' va Korzina chiqarish"
    Write-Host '  8. Tizim oynalari (Device Manager, Services, Disk Management...)'
    Write-Host "  9. Kompyuter nomini o'zgartirish"
    Write-Host '  0. Orqaga'
    $c = Read-Host 'Tanlang'
    switch ($c) {
        '1' { Sync-Time }
        '2' { Restart-Explorer }
        '3' { Reset-IconCache }
        '4' { Toggle-Extensions }
        '5' { Add-Keyboard }
        '6' { Toggle-ClassicMenu }
        '7' { Show-ThisPc }
        '8' { Open-SysTool }
        '9' { Rename-Pc }
        '0' { exit 0 }
        '' { exit 0 }
        default { Write-Host "Noto'g'ri tanlov." -ForegroundColor Red }
    }
    Pause-Enter
}
