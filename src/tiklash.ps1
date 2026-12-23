# tiklash.ps1 - Windows tizim fayllarini tiklash, Update ni nolga qaytarish, xavfsiz rejim.
if (-not (Require-Admin)) { Pause-Enter; exit 0 }

function Run-Sfc {
    Header 'SFC - tizim fayllarini tekshirish'
    Write-Host "10-30 daqiqa olishi mumkin. Oynani yopmang." -ForegroundColor Yellow
    $code = Invoke-Tool "$env:SystemRoot\System32\sfc.exe" '/scannow'
    Write-Host ''
    Write-Host "Agar 'tuzata olmadi' desa: avval 2 (DISM), keyin yana SFC." -ForegroundColor Cyan
    Write-Host "Batafsil log: $env:SystemRoot\Logs\CBS\CBS.log" -ForegroundColor DarkGray
}

function Run-Dism {
    Header 'DISM - Windows tasvirini tiklash'
    Write-Host 'Internet kerak (Windows Update dan fayl oladi). 10-40 daqiqa.' -ForegroundColor Yellow
    $dism = "$env:SystemRoot\System32\Dism.exe"
    [void](Invoke-Tool $dism '/Online /Cleanup-Image /ScanHealth')
    $code = Invoke-Tool $dism '/Online /Cleanup-Image /RestoreHealth'
    Show-Result ($code -eq 0) 'DISM tugadi. Endi SFC ni ishga tushiring (1).' "DISM xato kodi: $code (internetni tekshiring yoki Windows ISO dan /Source bilan)"
}

function Schedule-Chkdsk {
    Header 'CHKDSK - diskni keyingi yoqilishda tekshirish'
    Write-Host "Kompyuter qayta yoqilganda C: disk tekshiriladi (HDD da 1 soatgacha olishi mumkin)."
    if (-not (Ask-YesNo 'Rejalashtiraymi?')) { return }
    & cmd.exe /c 'echo Y| chkdsk C: /f /r' | Out-Host
    Write-Log 'CHKDSK rejalashtirildi'
    if (Ask-YesNo 'Hozir qayta yoqaymi?') { Restart-Computer -Force }
}

function Reset-WindowsUpdate {
    Header 'Windows Update ni nolga qaytarish'
    Write-Host 'Update "yuklanmayapti / xato 0x8..." bo''lganda. Yuklangan update fayllari qaytadan olinadi.'
    if (-not (Ask-YesNo 'Davom etamizmi?')) { return }
    $svcs = @('wuauserv', 'cryptSvc', 'bits', 'msiserver', 'usosvc')
    foreach ($s in $svcs) { Stop-Service -Name $s -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Seconds 2
    $stamp = Get-Date -Format 'yyyyMMddHHmmss'
    foreach ($d in @("$env:SystemRoot\SoftwareDistribution", "$env:SystemRoot\System32\catroot2")) {
        if (Test-Path -LiteralPath $d) {
            try { Rename-Item -LiteralPath $d -NewName ((Split-Path $d -Leaf) + '.old' + $stamp) -ErrorAction Stop; Write-Host "  Qayta nomlandi: $d" -ForegroundColor Green }
            catch { Write-Host "  Bo'lmadi: $d - $($_.Exception.Message)" -ForegroundColor Red }
        }
    }
    foreach ($s in $svcs) { Start-Service -Name $s -ErrorAction SilentlyContinue }
    Write-Log 'WU reset'
    Show-Result $true 'Tayyor. Settings -> Windows Update -> Check for updates bosing.' ''
    Write-Host "Eski papkalarni (.old...) keyinroq Tozalash bo'limida yoki qo'lda o'chirish mumkin." -ForegroundColor DarkGray
}

function Toggle-SafeMode {
    Header 'Xavfsiz rejim (Safe Mode)'
    $cur = (& bcdedit /enum '{current}' | Out-String)
    $on = ($cur -match 'safeboot')
    if ($on) {
        Write-Host 'Hozir: keyingi yoqilish XAVFSIZ REJIMDA bo''ladi.' -ForegroundColor Yellow
        if (Ask-YesNo 'Oddiy rejimga qaytaraymi?') { & bcdedit /deletevalue '{current}' safeboot | Out-Host; Write-Log 'SAFEMODE off' }
    } else {
        Write-Host "Keyingi yoqilishda xavfsiz rejim (+tarmoq). Virusni o'chirish yoki drayver muammosi uchun."
        Write-Host "MUHIM: ishingiz tugagach shu menyuga qaytib 'oddiy rejim' ni tanlang!" -ForegroundColor Yellow
        if (Ask-YesNo 'Yoqaymi?') {
            & bcdedit /set '{current}' safeboot network | Out-Host
            Write-Log 'SAFEMODE on'
            if (Ask-YesNo 'Hozir qayta yoqaymi?') { Restart-Computer -Force }
        }
    }
}

function Advanced-Startup {
    Write-Host "Kompyuter 'Advanced startup' (tiklash muhiti) menyusiga qayta yoqiladi:"
    Write-Host '  Startup Repair, System Restore, Uninstall Updates, Command Prompt, UEFI sozlamalari.'
    if (Ask-YesNo 'Hozir qayta yoqaymi?') { Write-Log 'ADV STARTUP'; & shutdown.exe /r /o /t 0 }
}

while ($true) {
    Header "WINDOWS'NI TIKLASH"
    Write-Host '  1. SFC /scannow - buzilgan tizim fayllarini tuzatish'
    Write-Host '  2. DISM RestoreHealth - Windows tasvirini tiklash (SFC dan oldin)'
    Write-Host '  3. CHKDSK - diskni keyingi yoqilishda tekshirish'
    Write-Host '  4. Windows Update ni nolga qaytarish'
    Write-Host '  5. Tiklash nuqtasi yaratish (katta o''zgarishdan oldin)'
    Write-Host '  6. Tiklash nuqtasiga qaytish (System Restore)'
    Write-Host '  7. Xavfsiz rejim: yoqish / o''chirish'
    Write-Host '  8. Advanced startup (tiklash muhiti) ga qayta yoqish'
    Write-Host '  0. Orqaga'
    $c = Read-Host 'Tanlang'
    switch ($c) {
        '1' { Run-Sfc }
        '2' { Run-Dism }
        '3' { Schedule-Chkdsk }
        '4' { Reset-WindowsUpdate }
        '5' { New-RestorePoint }
        '6' { Start-Process rstrui.exe }
        '7' { Toggle-SafeMode }
        '8' { Advanced-Startup }
        '0' { exit 0 }
        '' { exit 0 }
        default { Write-Host "Noto'g'ri tanlov." -ForegroundColor Red }
    }
    Pause-Enter
}
