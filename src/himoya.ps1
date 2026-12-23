# himoya.ps1 - USTA fleshkadagi vositalar o'zgarmaganini SHA256 bilan tekshirish.
# Begona kompyuterdan keyin virus .bat/.ps1/.exe larga yopishgan-yopishmaganini ko'rsatadi.

$Manifest = Join-Path $UstaRoot 'manifest.sha256'

function Get-Tracked {
    $files = @()
    $files += @(Get-Item -LiteralPath $env:USTA_BAT -ErrorAction SilentlyContinue)
    $files += @(Get-ChildItem -LiteralPath (Join-Path $UstaRoot 'tools') -Recurse -File -Force -ErrorAction SilentlyContinue)
    $files += @(Get-ChildItem -LiteralPath $UstaHome -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.Extension -match '(?i)^\.(lnk|exe|vbs|js|bat|cmd|inf|scr)$' -and $_.FullName -ne $env:USTA_BAT })
    return @($files | Where-Object { $_ } | Sort-Object FullName -Unique)
}

function Rel([string]$p) { $h = $UstaHome.TrimEnd('\'); if ($p.StartsWith($h, [StringComparison]::OrdinalIgnoreCase)) { return $p.Substring($h.Length).TrimStart('\') } return $p }

function New-Manifest {
    Header 'Etalon (manifest) yaratish'
    Write-Host "Hozirgi fayllar 'toza' deb qabul qilinadi. Buni faqat o'z kompyuteringizda, fleshka toza ekaniga ishonganda qiling."
    if (-not (Ask-YesNo 'Yaratamizmi?')) { return }
    $lines = @()
    foreach ($f in (Get-Tracked)) {
        $h = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256 -ErrorAction SilentlyContinue).Hash
        if ($h) { $lines += ('{0}  {1}' -f $h, (Rel $f.FullName)) }
    }
    Set-Content -LiteralPath $Manifest -Value $lines -Encoding ASCII
    Show-Result $true ("{0} ta fayl etaloni saqlandi: {1}" -f $lines.Count, $Manifest) ''
    Write-Host "Maslahat: manifest.sha256 nusxasini telefoningiz yoki GitHub'da ham saqlang." -ForegroundColor DarkGray
}

function Test-Manifest {
    Header 'Fleshka butunligini tekshirish'
    if (-not (Test-Path -LiteralPath $Manifest)) { Write-Host "Etalon yo'q. Avval 1-bandni bajaring." -ForegroundColor Yellow; return }
    $ref = @{}
    foreach ($l in (Get-Content -LiteralPath $Manifest)) { if ($l -match '^([0-9A-Fa-f]{64})\s+(.+)$') { $ref[$Matches[2]] = $Matches[1].ToUpper() } }
    $changed = @(); $new = @(); $seen = @{}
    foreach ($f in (Get-Tracked)) {
        $r = Rel $f.FullName
        if ($r -eq 'manifest.sha256') { continue }
        $seen[$r] = $true
        $h = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256 -ErrorAction SilentlyContinue).Hash
        if (-not $ref.ContainsKey($r)) { $new += $r }
        elseif ($ref[$r] -ne $h) { $changed += $r }
    }
    $missing = @($ref.Keys | Where-Object { -not $seen.ContainsKey($_) })
    if ($changed.Count + $new.Count + $missing.Count -eq 0) { Show-Result $true ("Hammasi joyida: {0} ta fayl o'zgarmagan" -f $ref.Count) ''; return }
    if ($changed.Count) { Write-Host "O'ZGARGAN fayllar:" -ForegroundColor Red; $changed | ForEach-Object { Write-Host "  $_" -ForegroundColor Red } }
    if ($new.Count) {
        Write-Host 'YANGI paydo bo''lgan fayllar:' -ForegroundColor Yellow
        foreach ($n in $new) {
            $c = 'Yellow'; if ($n -match '(?i)\.(exe|vbs|js|scr|lnk|cmd|bat|inf)$' -and $n -notmatch '^tools\\portable\\') { $c = 'Red' }
            Write-Host "  $n" -ForegroundColor $c
        }
    }
    if ($missing.Count) { Write-Host "YO'QOLGAN fayllar:" -ForegroundColor Yellow; $missing | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow } }
    Write-Log ("HIMOYA: changed={0} new={1} missing={2}" -f $changed.Count, $new.Count, $missing.Count)
    Write-Host ''
    Write-Host "USTA.bat yangilanganda ham o'zgargan bo'lib ko'rinadi." -ForegroundColor DarkGray
    Write-Host "O'zingiz o'zgartirgan bo'lsangiz - etalonni qayta yarating (1)." -ForegroundColor Cyan
    Write-Host "O'zgartirmagan bo'lsangiz - fleshkani 13-band bilan tozalang, skriptlarni GitHub zaxirangizdan qayta yozing." -ForegroundColor Cyan
}

function Protect-Root {
    Header "Fleshka ildiziga 'autorun.inf' qalqoni"
    if ((Get-UstaDrive) -eq $env:SystemDrive) { Write-Host 'USTA fleshkada emas. Uni fleshkadan ishga tushiring.' -ForegroundColor Yellow; return }
    $p = Join-Path ((Get-UstaDrive) + '\') 'autorun.inf'
    if (Test-Path -LiteralPath $p) {
        $it = Get-Item -LiteralPath $p -Force
        if ($it.PSIsContainer) { Write-Host "Qalqon allaqachon bor (autorun.inf papka)." -ForegroundColor Green; return }
        Write-Host "autorun.inf FAYL bor - bu virus belgisi bo'lishi mumkin! 13-band bilan tekshiring." -ForegroundColor Red; return
    }
    try {
        New-Item -ItemType Directory -Path $p -ErrorAction Stop | Out-Null
        & attrib.exe +h +s +r "$p"
        Show-Result $true "autorun.inf nomli yashirin papka yaratildi: ko'p fleshka viruslari endi autorun.inf yoza olmaydi" ''
    } catch { Show-Result $false '' $_.Exception.Message }
}

while ($true) {
    Header 'FLESHKA HIMOYASI'
    Write-Host '  1. Etalon yaratish (fayllar toza paytda)'
    Write-Host "  2. Tekshirish (begona kompyuterdan keyin)"
    Write-Host "  3. autorun.inf qalqonini o'rnatish"
    Write-Host '  0. Orqaga'
    $c = Read-Host 'Tanlang'
    switch ($c) {
        '1' { New-Manifest }
        '2' { Test-Manifest }
        '3' { Protect-Root }
        '0' { exit 0 }
        '' { exit 0 }
        default { Write-Host "Noto'g'ri tanlov." -ForegroundColor Red }
    }
    Pause-Enter
}
