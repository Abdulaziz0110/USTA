# fleshka.ps1 - "Yorliq virusi" (shortcut virus) tozalash: yashirilgan fayllarni qaytarish,
# shubhali .lnk / autorun.inf / skriptlarni topish, kompyuterda autorun ni o'chirish.

function Pick-Drive {
    $d = @(Get-CimInstance Win32_LogicalDisk -ErrorAction SilentlyContinue | Where-Object { $_.DriveType -eq 2 -or ($_.DriveType -eq 3 -and $_.DeviceID -ne $env:SystemDrive) })
    if ($d.Count -eq 0) { Write-Host 'Fleshka topilmadi.' -ForegroundColor Yellow; return $null }
    $ustaDrive = Get-UstaDrive
    for ($i = 0; $i -lt $d.Count; $i++) {
        $t = if ($d[$i].DriveType -eq 2) { 'fleshka' } else { 'disk' }
        $m = ''; if ($d[$i].DeviceID -eq $ustaDrive) { $m = '<- USTA shu yerda' }
        Write-Host ('{0,3}. {1}  {2,-18} {3,-8} {4,10}  {5}' -f ($i + 1), $d[$i].DeviceID, (Cut $d[$i].VolumeName 18), $t, (Fmt-Size $d[$i].Size), $m)
    }
    $s = Parse-Selection (Read-Host 'Qaysi disk? (Enter = bekor)') $d.Count
    if ($s.Count -eq 0) { return $null }
    return ($d[$s[0] - 1].DeviceID + '\')
}

$Sh = $WshShell

function Get-LnkTarget([string]$p) {
    try { $l = $Sh.CreateShortcut($p); return ("{0} {1}" -f $l.TargetPath, $l.Arguments) } catch { return '' }
}

function Scan-Drive([string]$root) {
    $found = @()
    $items = @(Get-ChildItem -LiteralPath $root -Force -ErrorAction SilentlyContinue)
    foreach ($i in $items) {
        if ($i.Name -in @('System Volume Information', '$RECYCLE.BIN', '_KARANTIN')) { continue }
        $reason = ''
        $ext = $i.Extension.ToLower()
        if ($i.Name -ieq 'autorun.inf' -and $i.PSIsContainer) { continue }
        if ($i.Name -ieq 'autorun.inf') { $reason = 'autorun.inf (avtomatik ishga tushirish)' }
        elseif ($ext -eq '.lnk') {
            $t = Get-LnkTarget $i.FullName
            if ($t -match '(?i)(cmd|wscript|cscript|rundll32|powershell|mshta|regsvr32)(\.exe)?\b|\.(vbs|js|jse|wsf|bat|cmd)\b') { $reason = "zararli yorliq -> $(Cut $t 60)" }
            else { $reason = "yorliq -> $(Cut $t 60) (tekshiring)" }
        }
        elseif ($ext -in @('.vbs', '.vbe', '.js', '.jse', '.wsf', '.scr', '.pif') -and ($i.Attributes -band [IO.FileAttributes]::Hidden)) { $reason = "yashirin skript ($ext)" }
        elseif ($ext -in @('.exe', '.com', '.cmd', '.bat') -and ($i.Attributes -band [IO.FileAttributes]::Hidden)) { $reason = "yashirin dastur ($ext)" }
        elseif ($i.PSIsContainer -and $i.Name -match '^(?i)(RECYCLER|\$RECYCLE|System32|WindowsServices|Tmp)$' -and ($i.Attributes -band [IO.FileAttributes]::Hidden)) { $reason = 'shubhali yashirin papka' }
        if ($reason) { $found += [pscustomobject]@{ Path = $i.FullName; Name = $i.Name; Reason = $reason; IsDir = $i.PSIsContainer } }
    }
    $hidden = @($items | Where-Object { ($_.Attributes -band [IO.FileAttributes]::Hidden) -and $_.Name -notin @('System Volume Information', '$RECYCLE.BIN', 'autorun.inf') -and -not ($found | Where-Object Path -eq $_.FullName) })
    return @{ Bad = $found; Hidden = $hidden }
}

function Clean-Drive {
    Header 'Fleshkani yorliq virusidan tozalash'
    $root = Pick-Drive
    if (-not $root) { return }
    $isUsta = ($root.Substring(0, 2) -eq (Get-UstaDrive))
    $r = Scan-Drive $root
    Write-Host ''
    if ($r.Bad.Count -eq 0) { Write-Host 'Shubhali fayl topilmadi.' -ForegroundColor Green }
    else {
        Write-Host 'Shubhali fayllar:' -ForegroundColor Yellow
        for ($i = 0; $i -lt $r.Bad.Count; $i++) { Write-Host ('{0,3}. {1,-30} {2}' -f ($i + 1), (Cut $r.Bad[$i].Name 30), $r.Bad[$i].Reason) -ForegroundColor Yellow }
    }
    Write-Host ("Yashirib qo'yilgan oddiy fayl/papkalar: {0}" -f $r.Hidden.Count)
    foreach ($h in ($r.Hidden | Select-Object -First 15)) { Write-Host ('      ' + $h.Name) -ForegroundColor DarkGray }

    if ($r.Bad.Count -gt 0) {
        $in = Read-Host "Karantinga olinadigan raqamlar (999 = hammasi, Enter = o'tkazish)"
        if ($in) {
            foreach ($n in (Parse-Selection $in $r.Bad.Count)) {
                $x = $r.Bad[$n - 1]
                if (Move-ToQuarantine $x.Path (Join-Path $root '_KARANTIN')) { Write-Host "  Karantinga olindi: $($x.Name)" -ForegroundColor Green }
            }
        }
    }
    if ($r.Hidden.Count -gt 0 -and (Ask-YesNo 'Yashirilgan fayllarni qayta ko''rinadigan qilaymi?')) {
        Write-Host 'Atributlar tiklanmoqda (katta fleshkada biroz vaqt oladi)...'
        if ($isUsta) {
            foreach ($h in $r.Hidden) { & attrib.exe -h -s -r "$($h.FullName)" /s /d 2>$null }
        } else {
            & attrib.exe -h -s -r "$($root)*" /s /d 2>$null
        }
        Show-Result $true "Fayllar ko'rinadigan bo'ldi" ''
        Write-Log "FLESHKA attrib tiklandi: $root"
    }
    Write-Host ''
    Write-Host "Fleshka qayta zararlanaversa: virus shu KOMPYUTERDA. bosh menyu 17-band, KVRT bilan to'liq tekshiring." -ForegroundColor Cyan
}

function Disable-Autorun {
    if (-not (Require-Admin)) { return }
    $k = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer'
    if (-not (Test-Path $k)) { New-Item -Path $k -Force | Out-Null }
    Set-ItemProperty -Path $k -Name NoDriveTypeAutoRun -Value 255 -Type DWord
    Set-ItemProperty -Path $k -Name NoAutorun -Value 1 -Type DWord
    Show-Result $true "Bu kompyuterda fleshka/CD avtomatik ishga tushishi o'chirildi" ''
}

function Find-Infection {
    Header 'Kompyuterdagi tipik fleshka virusi izlari'
    $hits = @()
    $runKeys = @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run')
    foreach ($k in $runKeys) {
        $p = Get-ItemProperty -Path $k -ErrorAction SilentlyContinue
        if (-not $p) { continue }
        foreach ($v in ($p.PSObject.Properties | Where-Object { $_.Name -notlike 'PS*' })) {
            if ([string]$v.Value -match '(?i)wscript|cscript|\.vbs|\.js\b|mshta|AppData\\Roaming\\[^\\]+\.(exe|vbs)') { $hits += "$k : $($v.Name) = $($v.Value)" }
        }
    }
    foreach ($d in @("$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup", "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Startup")) {
        foreach ($f in @(Get-ChildItem -LiteralPath $d -Force -ErrorAction SilentlyContinue | Where-Object { $_.Extension -match '(?i)\.(vbs|js|jse|wsf)$' })) { $hits += "Startup: $($f.FullName)" }
    }
    if ($hits.Count -eq 0) { Write-Host 'Tipik izlar topilmadi (bu kafolat emas - KVRT bilan tekshiring).' -ForegroundColor Green }
    else {
        Write-Host 'Shubhali avtozapusk yozuvlari:' -ForegroundColor Yellow
        $hits | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow }
        Write-Host "O'chirish: bosh menyu 11-band, keyin 4, yoki Autoruns dasturi. Keyin KVRT bilan tekshiring." -ForegroundColor Cyan
    }
}

while ($true) {
    Header 'FLESHKA VIRUSI (YORLIQ VIRUSI)'
    Write-Host '  1. Fleshkani tekshirish va tozalash (yashirilgan fayllarni qaytarish)'
    Write-Host "  2. Bu kompyuterda fleshka autorun'ini o'chirish (himoya)"
    Write-Host '  3. Kompyuterda fleshka virusining izlarini qidirish'
    Write-Host '  4. Karantindan joyiga qaytarish'
    Write-Host '  0. Orqaga'
    $c = Read-Host 'Tanlang'
    switch ($c) {
        '1' { Clean-Drive }
        '2' { Disable-Autorun }
        '3' { Find-Infection }
        '4' { $dq = Pick-Drive; if ($dq) { Restore-Quarantine (Join-Path $dq '_KARANTIN') } }
        '0' { exit 0 }
        '' { exit 0 }
        default { Write-Host "Noto'g'ri tanlov." -ForegroundColor Red }
    }
    Pause-Enter
}
