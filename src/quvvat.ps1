# quvvat.ps1 - Hibernation, Fast Startup, uyqu vaqtlari, quvvat rejasi, batareya/energiya hisobotlari.
# Eski +hibernation.bat / -hibernation.bat shu yerga ko'chirildi (admin tekshiruvi bilan).

$FsKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power'

function Show-State {
    $hib = Test-Path -LiteralPath "$env:SystemDrive\hiberfil.sys"
    $fs = (Get-ItemProperty -Path $FsKey -ErrorAction SilentlyContinue).HiberbootEnabled
    $hibSize = ''
    if ($hib) { try { $hibSize = ' (' + (Fmt-Size (Get-Item -LiteralPath "$env:SystemDrive\hiberfil.sys" -Force).Length) + ' joy egallaydi)' } catch {} }
    Write-Host ("  Hibernation : {0}{1}" -f $(if ($hib) { 'YOQIQ' } else { "o'chiq" }), $hibSize)
    Write-Host ("  Fast Startup: {0}" -f $(if ($fs -eq 1) { 'YOQIQ' } else { "o'chiq" }))
    $plan = (& powercfg /getactivescheme | Out-String).Trim()
    Write-Host "  Reja        : $plan"
}

function Set-Hibernate([bool]$on) {
    if (-not (Require-Admin)) { return }
    & powercfg /hibernate $(if ($on) { 'on' } else { 'off' }) | Out-Host
    Show-Result ($LASTEXITCODE -eq 0) $(if ($on) { 'Hibernation yoqildi' } else { "Hibernation o'chirildi (hiberfil.sys o'chdi, C: da joy bo'shadi)" }) 'powercfg xato berdi'
}

function Set-FastStartup([bool]$on) {
    if (-not (Require-Admin)) { return }
    if ($on -and -not (Test-Path -LiteralPath "$env:SystemDrive\hiberfil.sys")) { Write-Host 'Fast Startup uchun avval Hibernation yoqiladi.' -ForegroundColor Yellow; & powercfg /hibernate on | Out-Null }
    try {
        Set-ItemProperty -Path $FsKey -Name HiberbootEnabled -Value $(if ($on) { 1 } else { 0 }) -Type DWord -ErrorAction Stop
        Show-Result $true $(if ($on) { 'Fast Startup yoqildi' } else { "Fast Startup o'chirildi: endi 'Shut down' haqiqiy o'chirish bo'ladi" }) ''
    } catch { Show-Result $false '' $_.Exception.Message }
    if (-not $on) { Write-Host "Fast Startup o'chiq bo'lsa drayver, Wi-Fi, Update va dual-boot muammolari kamayadi." -ForegroundColor DarkGray }
}

function Set-Sleep {
    Header 'Ekran va uyqu vaqtlari (daqiqa, 0 = hech qachon)'
    $mon = Read-Host 'Ekran o''chishi - tokda (masalan 15)'
    $slp = Read-Host 'Uyquga ketish - tokda (masalan 0)'
    $monB = Read-Host 'Ekran o''chishi - batareyada (Enter = o''tkazish)'
    $slpB = Read-Host 'Uyquga ketish - batareyada (Enter = o''tkazish)'
    foreach ($p in @(@('monitor-timeout-ac', $mon), @('standby-timeout-ac', $slp), @('monitor-timeout-dc', $monB), @('standby-timeout-dc', $slpB))) {
        if ($p[1] -match '^\d+$') { & powercfg /change $p[0] $p[1] | Out-Null; Write-Host ("  {0} = {1}" -f $p[0], $p[1]) -ForegroundColor Green }
    }
    Write-Log "SLEEP mon=$mon slp=$slp"
}

function Pick-Plan {
    Header 'Quvvat rejasi'
    $lines = @(& powercfg /list)
    $plans = @()
    foreach ($l in $lines) {
        if ($l -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})\s+\((.+?)\)(\s*\*)?') {
            $plans += [pscustomobject]@{ Guid = $Matches[1]; Name = $Matches[2]; Active = [bool]$Matches[3] }
        }
    }
    if ($plans.Count -eq 0) { Write-Host 'Rejalar topilmadi.'; return }
    for ($i = 0; $i -lt $plans.Count; $i++) { Write-Host ('{0,3}. {1} {2}' -f ($i + 1), $plans[$i].Name, $(if ($plans[$i].Active) { '<- hozirgi' } else { '' })) }
    Write-Host '  99. High performance rejasini qo''shish (yo''q bo''lsa)'
    $in = Read-Host 'Tanlang (Enter = orqaga)'
    if ($in -eq '99') { & powercfg -duplicatescheme 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c | Out-Host; return }
    $s = Parse-Selection $in $plans.Count
    if ($s.Count -gt 0) { & powercfg /setactive $plans[$s[0] - 1].Guid; Show-Result ($LASTEXITCODE -eq 0) ("Faol reja: " + $plans[$s[0] - 1].Name) 'Xato' }
}

function Battery-Report {
    $p = Join-Path (Get-UstaDir 'reports') ("{0}_batareya_{1}.html" -f $PcTag, (Get-Date -Format 'yyyyMMdd_HHmm'))
    & powercfg /batteryreport /output "$p" | Out-Host
    if (Test-Path -LiteralPath $p) { Write-Host "Hisobot: $p" -ForegroundColor Green; Write-Host "'Design capacity' va 'Full charge capacity' ni solishtiring: farq katta bo'lsa batareya eskirgan." -ForegroundColor DarkGray; Open-Path $p }
    else { Write-Host "Batareya topilmadi (stol kompyuteri)." -ForegroundColor Yellow }
}

function Energy-Report {
    if (-not (Require-Admin)) { return }
    $p = Join-Path (Get-UstaDir 'reports') ("{0}_energiya_{1}.html" -f $PcTag, (Get-Date -Format 'yyyyMMdd_HHmm'))
    Write-Host '60 soniya kuzatiladi, kompyuterga tegmang...'
    & powercfg /energy /output "$p" /duration 60 | Out-Host
    if (Test-Path -LiteralPath $p) { Open-Path $p }
}

function Wake-Sources {
    Header "Kompyuterni o'z-o'zidan uyg'otayotganlar"
    Write-Host 'Oxirgi uyg''otgan:' -ForegroundColor Cyan
    & powercfg /lastwake | Out-Host
    Write-Host 'Uyg''ota oladigan qurilmalar:' -ForegroundColor Cyan
    & powercfg /devicequery wake_armed | Out-Host
    Write-Host 'Uyg''otish taymerlari:' -ForegroundColor Cyan
    & powercfg /waketimers | Out-Host
}

while ($true) {
    Header 'QUVVAT'
    Show-State
    Write-Host ''
    Write-Host '  1. Hibernation yoqish            2. Hibernation o''chirish (C: da joy bo''shaydi)'
    Write-Host '  3. Fast Startup yoqish           4. Fast Startup o''chirish (tavsiya)'
    Write-Host '  5. Ekran / uyqu vaqtlarini sozlash'
    Write-Host '  6. Quvvat rejasini tanlash'
    Write-Host '  7. Batareya hisoboti (HTML)'
    Write-Host '  8. Energiya muammolari hisoboti (60 soniya)'
    Write-Host "  9. Kompyuter o'zi uyg'onib ketyapti - sababini ko'rish"
    Write-Host '  0. Orqaga'
    $c = Read-Host 'Tanlang'
    switch ($c) {
        '1' { Set-Hibernate $true }
        '2' { Set-Hibernate $false }
        '3' { Set-FastStartup $true }
        '4' { Set-FastStartup $false }
        '5' { Set-Sleep }
        '6' { Pick-Plan }
        '7' { Battery-Report }
        '8' { Energy-Report }
        '9' { Wake-Sources }
        '0' { exit 0 }
        '' { exit 0 }
        default { Write-Host "Noto'g'ri tanlov." -ForegroundColor Red }
    }
    Pause-Enter
}
