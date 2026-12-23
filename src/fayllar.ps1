# fayllar - saralash, arxivlash, bo'laklash, ko'chirish, tekshirish, takror fayllar
$SkipAny = @('System Volume Information', '$RECYCLE.BIN', 'AppData', '_KARANTIN', '_USTA_KARANTIN', '_TAKROR')
$SkipRoot = @('Windows', 'Program Files', 'Program Files (x86)', 'ProgramData', 'Recovery', 'PerfLogs', 'Windows.old', 'MSOCache', '$WinREAgent', 'Documents and Settings', 'Config.Msi', '$Windows.~BT', '$Windows.~WS', '$SysReset')
$VolBytes = 1800000000
$Utf8 = New-Object System.Text.UTF8Encoding($false)
$Cats = @(
    @{ Name = '01_Rasmlar'; Flat = 'Rasmlar'; Store = $true; Ext = 'jpg jpeg png gif bmp webp heic heif tif tiff svg ico raw cr2 nef arw dng' },
    @{ Name = '02_Videolar'; Flat = 'Videolar'; Store = $true; Ext = 'mp4 mkv avi mov wmv flv webm 3gp mpg mpeg m4v ts vob m2ts' },
    @{ Name = '03_Audio'; Flat = 'Audio'; Store = $true; Ext = 'mp3 wav flac aac ogg m4a wma amr opus mid' },
    @{ Name = '04_Hujjatlar'; Flat = 'Hujjatlar'; Store = $false; Ext = 'doc docx xls xlsx ppt pptx pdf txt rtf odt ods odp csv djvu epub' },
    @{ Name = '05_Arxivlar'; Flat = 'Arxivlar'; Store = $true; Ext = 'zip rar 7z tar gz bz2 xz iso' },
    @{ Name = '06_Dasturlar'; Flat = 'Dasturlar'; Store = $true; Ext = 'exe msi apk cab' },
    @{ Name = '07_Boshqa'; Flat = 'Boshqa'; Store = $false; Ext = '' }
)
$ExtMap = @{}
foreach ($c in $Cats) { foreach ($e in ($c.Ext -split '\s+')) { if ($e) { $ExtMap['.' + $e] = $c } } }
function Get-Cat([string]$ext) { $k = $ext.ToLower(); if ($ExtMap.ContainsKey($k)) { return $ExtMap[$k] } return $Cats[6] }

function Ask-Folder([string]$q) {
    $s = ([string](Read-Host $q)).Trim().Trim('"')
    if (-not $s) { return $null }
    if ($s -match '^[A-Za-z]:?$') { $s = $s.Substring(0, 1) + ':\' }
    if (-not (Test-Path -LiteralPath $s -PathType Container)) { Write-Host "Papka topilmadi: $s" -ForegroundColor Red; return $null }
    return (Get-Item -LiteralPath $s -Force).FullName
}
function Ask-OutFolder([string]$q) {
    $s = ([string](Read-Host $q)).Trim().Trim('"')
    if (-not $s) { return $null }
    if ($s -match '^[A-Za-z]:?$') { $s = $s.Substring(0, 1) + ':\' }
    if ($s -notmatch '^([A-Za-z]:\\|\\\\)') { Write-Host "To'liq yo'l yozing, masalan E:\Zaxira" -ForegroundColor Red; return $null }
    try { New-Item -ItemType Directory -Path $s -Force -ErrorAction Stop | Out-Null; return (Get-Item -LiteralPath $s -Force).FullName }
    catch { Write-Host ('Papka ochilmadi: ' + $_.Exception.Message) -ForegroundColor Red; return $null }
}
function Show-Drives {
    foreach ($d in @(Get-CimInstance Win32_LogicalDisk -ErrorAction SilentlyContinue | Where-Object { $_.Size })) {
        Write-Host ("   {0}\  {1,-16} bo'sh {2,10} / {3}" -f $d.DeviceID, (Cut $d.VolumeName 16), (Fmt-Size $d.FreeSpace), (Fmt-Size $d.Size)) -ForegroundColor DarkGray
    }
}

# Papkama-papka yuradi, hammasini xotiraga yig'maydi (2 GB RAM uchun). Kirib bo'lmagan joylar $WalkErr ga yoziladi.
$script:WalkErr = New-Object System.Collections.Generic.List[string]
$script:WalkSkip = New-Object System.Collections.Generic.List[string]
function Walk-Tree([string]$root, [string]$skipFull) {
    $script:WalkErr.Clear(); $script:WalkSkip.Clear()
    $isDriveRoot = ($root -match '^[A-Za-z]:\\?$')
    $st = New-Object System.Collections.Stack
    $st.Push($root)
    while ($st.Count -gt 0) {
        $dir = [string]$st.Pop()
        $ge = $null
        $kids = Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue -ErrorVariable ge
        if ($ge) { $script:WalkErr.Add($dir) }
        foreach ($k in $kids) {
            if (-not $k.PSIsContainer) { $k; continue }
            if ($skipFull -and $k.FullName.TrimEnd('\') -ieq $skipFull.TrimEnd('\')) { continue }
            if ($SkipAny -contains $k.Name -or $k.Name -like 'SARALASH_*') { $script:WalkSkip.Add($k.FullName); continue }
            if ($isDriveRoot -and $dir.TrimEnd('\') -ieq $root.TrimEnd('\') -and $SkipRoot -contains $k.Name) { $script:WalkSkip.Add($k.FullName); continue }
            if (($k.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
                # Yo'naltiruvchi papka (junction) cheksiz aylanishga olib keladi. OneDrive papkasi esa oddiy hisoblanadi.
                $lt = $k.PSObject.Properties['LinkType']
                if (-not $lt -or $lt.Value) { continue }
            }
            $k
            $st.Push($k.FullName)
        }
    }
}

# ---- Arxivlagich ----
$script:Arc = $null
function Find-Archiver {
    if ($script:Arc) { return $script:Arc }
    $pf = @($env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramW6432) | Where-Object { $_ } | Select-Object -Unique
    $c7 = @((Join-Path $UstaHome '7z.exe'), (Join-Path $UstaRoot 'tools\portable\7-Zip\7z.exe')); $cr = @()
    foreach ($p in $pf) { $c7 += (Join-Path $p '7-Zip\7z.exe'); $cr += (Join-Path $p 'WinRAR\Rar.exe') }
    foreach ($p in $c7) { if (Test-Path -LiteralPath $p) { $script:Arc = @{ Kind = '7z'; Exe = $p; Ext = '.zip'; Type = '-tzip' }; return $script:Arc } }
    foreach ($p in $cr) { if (Test-Path -LiteralPath $p) { $script:Arc = @{ Kind = 'rar'; Exe = $p; Ext = '.rar'; Type = '' }; return $script:Arc } }
    $r = Join-Path (Get-UstaDir 'tools\portable\7-Zip') '7zr.exe'
    if (-not (Test-Path -LiteralPath $r)) {
        Write-Host '7-Zip ham, WinRAR ham topilmadi.' -ForegroundColor Yellow
        if (-not (Ask-YesNo "Bepul 7-Zip'ning kichik faylini (7zr.exe, ~0.6 MB) yuklab olaymi?")) { return $null }
        $r = Get-GitHubAsset 'ip7z/7zip' '^7zr\.exe$' (Split-Path $r -Parent)
        if (-not $r) { Write-Host '7-zip.org saytidan 7-Zip ni o''rnatib, qayta kiring.' -ForegroundColor Yellow; return $null }
    }
    $script:Arc = @{ Kind = '7z'; Exe = $r; Ext = '.7z'; Type = '-t7z' }
    return $script:Arc
}
function Pack-List([string]$cwd, [string]$listFile, [string]$outNoExt, [bool]$store) {
    # Aniq ro'yxat bo'yicha arxivlaydi: nima sanalgan bo'lsa, aynan o'sha arxivga tushadi.
    $a = $script:Arc
    if ($a.Kind -eq '7z') { $v = @('a', $a.Type, $(if ($store) { '-mx=1' } else { '-mx=5' }), "-v${VolBytes}b", '-scsUTF-8', '-y', ($outNoExt + $a.Ext), ('@' + $listFile)) }
    else { $v = @('a', $(if ($store) { '-m1' } else { '-m3' }), "-v${VolBytes}b", '-scul', '-o+', '-y', ($outNoExt + $a.Ext), ('@' + $listFile)) }
    return (Run-Exe $a.Exe $v $cwd)
}
function New-ListWriter([string]$path) {
    # Rar ro'yxatni UTF-16 da, 7-Zip UTF-8 da o'qiydi.
    if ($script:Arc.Kind -eq 'rar') { return (New-Object IO.StreamWriter($path, $false, [Text.Encoding]::Unicode)) }
    return (New-Object IO.StreamWriter($path, $false, $Utf8))
}

# ================= 1. Saralash va arxivlash =================
function Sort-Archive {
    Header 'FAYLLARNI SARALAB ARXIVLASH'
    Write-Host "Rasm, video, audio, hujjat va boshqalar alohida arxiv bo'ladi (har bo'lak 1.8 GB, Telegramga sig'adi)."
    Write-Host "Asl fayllar o'chirilmaydi. Tok uzilsa, shu bandni o'sha papkalar bilan qayta oching - davom etadi."
    if (-not (Find-Archiver)) { return }
    Show-Drives
    $src = Ask-Folder 'Qaysi disk yoki papka saralansin (masalan D:\)'
    if (-not $src) { return }
    $o = Ask-OutFolder "Natija qayerga (masalan E:\; o'sha disk ham bo'ladi)"
    if (-not $o) { return }
    $out = Join-Path $o ('SARALASH_' + ($src -replace '[:\\ ]', '_'))
    $zipDir = Join-Path $out 'Zip'; $lists = Join-Path $out '_royxat'
    foreach ($d in @($out, $zipDir, $lists)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    $done = { param($k) Test-Path -LiteralPath (Join-Path $out "_done_$k") }
    $mark = { param($k) Set-Content -LiteralPath (Join-Path $out "_done_$k") -Value (Get-Date -Format s) -Encoding ASCII }
    Write-Host ''
    Write-Host "Manba : $src" -ForegroundColor Green
    Write-Host "Natija: $out" -ForegroundColor Green
    Write-Log "SARALASH $src -> $out"

    # --- virus ---
    if (-not (& $done 'virus')) {
        if (Ask-YesNo "Virusga o'xshash yorliq va skriptlar karantinga ko'chirilsinmi? (qaytarsa bo'ladi)") {
            Scan-Suspicious $src $out
            if (Ask-YesNo "Windows Defender bilan ham tekshiraymi? (uzoq davom etadi)") { Run-Defender $src }
        }
        & $mark 'virus'
    }

    # --- sanash ---
    $statFile = Join-Path $lists 'hisob.txt'
    $stat = @{}; $script:tN = 0; $script:tB = [double]0; $script:pN = 0
    foreach ($c in $Cats) { $stat[$c.Name] = @{ N = 0; B = [double]0 } }
    if ((& $done 'royxat') -and (Test-Path -LiteralPath $statFile)) {
        Write-Host "Ro'yxat avval tuzilgan - davom etadi." -ForegroundColor DarkGray
        foreach ($ln in (Get-Content -LiteralPath $statFile)) {
            $p = $ln -split '\|'
            if ($p[0] -eq 'JAMI') { $script:tN = [int]$p[1]; $script:tB = [double]$p[2]; $script:pN = [int]$p[3] }
            elseif ($stat.ContainsKey($p[0])) { $stat[$p[0]].N = [int]$p[1]; $stat[$p[0]].B = [double]$p[2] }
        }
    } else {
        Header "Fayllar sanalmoqda"
        $w = @{}; foreach ($c in $Cats) { $w[$c.Name] = New-ListWriter (Join-Path $lists ($c.Name + '.txt')) }
        $prob = New-Object IO.StreamWriter((Join-Path $out 'MUAMMOLI_fayllar.txt'), $false, (New-Object Text.UTF8Encoding($true)))
        $base = $src.TrimEnd('\').Length + 1
        try {
            Walk-Tree $src $out | ForEach-Object {
                $f = $_
                if ($f.PSIsContainer) { return }
                if ($f.Name -eq 'desktop.ini' -or $f.Name -eq 'Thumbs.db' -or $f.Extension -ieq '.lnk') { return }
                $script:tN++; $script:tB += [double]$f.Length
                if (($script:tN % 200) -eq 0) { Write-Host ("`r  {0} ta fayl, {1}        " -f $script:tN, (Fmt-Size $script:tB)) -NoNewline }
                $why = ''
                if ($f.Length -eq 0) { $why = "bo'sh fayl" }
                else { $fs = $null; try { $fs = [IO.File]::Open($f.FullName, 'Open', 'Read', 'ReadWrite'); [void]$fs.ReadByte() } catch { $why = "o'qib bo'lmadi" } finally { if ($fs) { $fs.Close() } } }
                if ($why) { $script:pN++; $prob.WriteLine($why + ' | ' + $f.FullName); return }
                $c = Get-Cat $f.Extension
                $stat[$c.Name].N++; $stat[$c.Name].B += [double]$f.Length
                $w[$c.Name].WriteLine($f.FullName.Substring($base))
            }
            foreach ($e in $script:WalkErr) { $prob.WriteLine("papkaga to'liq kirib bo'lmadi | " + $e) }
            foreach ($e in $script:WalkSkip) { $prob.WriteLine("tizim papkasi, olinmadi | " + $e) }
        } finally { foreach ($x in $w.Values) { $x.Close() }; $prob.Close() }
        $l = @("JAMI|$($script:tN)|$([long]$script:tB)|$($script:pN)")
        foreach ($c in $Cats) { $l += ('{0}|{1}|{2}' -f $c.Name, $stat[$c.Name].N, [long]$stat[$c.Name].B) }
        Set-Content -LiteralPath $statFile -Value $l -Encoding ASCII
        & $mark 'royxat'
        Write-Host ''
        if ($script:WalkErr.Count) { Write-Host ("  DIQQAT: {0} ta papkaga to'liq kirib bo'lmadi. Ro'yxati MUAMMOLI_fayllar.txt da." -f $script:WalkErr.Count) -ForegroundColor Yellow }
    }
    foreach ($c in $Cats) { Write-Host ('  {0,-14} {1,7} ta  {2,10}' -f $c.Name, $stat[$c.Name].N, (Fmt-Size $stat[$c.Name].B)) }
    Write-Host ("  {0,-14} {1,7} ta  (o'qilmadi yoki bo'sh)" -f 'Muammoli', $script:pN)

    # --- arxiv ---
    $left = @()
    foreach ($c in $Cats) {
        $s = $stat[$c.Name]
        if ($s.N -eq 0) { continue }
        if (& $done ('zip_' + $c.Name)) { Write-Host ('  {0}: tayyor' -f $c.Name) -ForegroundColor DarkGray; continue }
        Header ('Arxivlanmoqda: {0}  ({1} ta, {2})' -f $c.Name, $s.N, (Fmt-Size $s.B))
        # Tugamagan eski bo'laklar tozalanadi (faqat shu dastur yaratgan arxiv bo'laklari).
        Get-ChildItem -LiteralPath $zipDir -Filter ($c.Name + '.*') -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
        $free = Get-FreeBytes $out
        if ($free -gt 0 -and $free -lt ($s.B * 1.02)) {
            Write-Host ("  Joy yetmaydi: kerak ~{0}, bor {1}. Tayyor arxivlarni boshqa joyga ko'chirib, qayta kiring." -f (Fmt-Size $s.B), (Fmt-Size $free)) -ForegroundColor Yellow
            $left += $c.Name; continue
        }
        $code = Pack-List $src (Join-Path $lists ($c.Name + '.txt')) (Join-Path $zipDir $c.Name) $c.Store
        Write-Log ("ARXIV {0}: kod {1}" -f $c.Name, $code)
        if ($code -eq 0) { & $mark ('zip_' + $c.Name); Write-Host '  Tayyor.' -ForegroundColor Green }
        elseif ($code -eq 1) { & $mark ('zip_' + $c.Name); Write-Host "  Tayyor, lekin ayrim fayl olinmadi (band bo'lgan). 5-band bilan tekshiring." -ForegroundColor Yellow }
        else { $left += $c.Name; Write-Host "  XATO (kod $code). Bu tur tayyor emas." -ForegroundColor Red }
    }
    $r = @('USTA - saralash hisoboti', (Get-Date -Format 'yyyy-MM-dd HH:mm'), "Manba: $src", '')
    foreach ($c in $Cats) { $r += ('{0,-14} {1,7} ta  {2}' -f $c.Name, $stat[$c.Name].N, (Fmt-Size $stat[$c.Name].B)) }
    $r += "Muammoli       $($script:pN) ta (MUAMMOLI_fayllar.txt)"
    $r += "Tugamagan: " + $(if ($left.Count) { $left -join ', ' } else { "yo'q" })
    $r += '', "Ochish: hamma bo'lakni bitta papkaga qo'ying va BIRINCHISINI (.part1.rar yoki .001) oching."
    [IO.File]::WriteAllText((Join-Path $out 'HISOBOT.txt'), ($r -join "`r`n"), $Utf8)
    Write-Host ''
    if ($left.Count) { Write-Host ('TUGAMADI: ' + ($left -join ', ') + '. Shu bandni qayta oching.') -ForegroundColor Red }
    else {
        Write-Host "TAYYOR: $zipDir" -ForegroundColor Green
        Write-Host "Aslini o'chirishdan oldin: 5-band bilan arxivni tekshiring va boshqa diskka yoki telefonga nusxalang." -ForegroundColor Yellow
    }
}
function Scan-Suspicious([string]$src, [string]$out) {
    Header "Virusga o'xshash fayllar qidirilmoqda"
    $kar = Join-Path $out '_KARANTIN'
    $script:sU = 0; $script:sQ = 0; $script:sN = 0
    $H = [IO.FileAttributes]::Hidden; $S = [IO.FileAttributes]::System
    Walk-Tree $src $out | ForEach-Object {
        $it = $_
        $script:sN++; if (($script:sN % 500) -eq 0) { Write-Host ("`r  {0} ta tekshirildi        " -f $script:sN) -NoNewline }
        if (Get-Suspicion $it $src) { if (Move-ToQuarantine $it.FullName $kar) { $script:sQ++ }; return }
        if ($it.Name -eq 'desktop.ini' -or $it.Name -eq 'Thumbs.db') { return }
        # Yorliq virusi papkani Hidden+System qilib yashiradi - faqat shu ikkalasi birga bo'lsa ochiladi.
        if (($it.Attributes -band $H) -and ($it.Attributes -band $S)) {
            try { $it.Attributes = ($it.Attributes -band (-bnot $H) -band (-bnot $S)); $script:sU++ } catch {}
        }
    }
    Write-Host ''
    Write-Host ("  Ko'rinadigan qilindi: {0}   Karantinga olindi: {1}" -f $script:sU, $script:sQ) -ForegroundColor Green
    if ($script:sQ) { Write-Host "  Qaytarish: 7-band. Joyi: $kar" -ForegroundColor DarkGray }
}
function Run-Defender([string]$path) {
    $mp = $null
    foreach ($d in @("$env:ProgramData\Microsoft\Windows Defender\Platform", "$env:ProgramFiles\Windows Defender")) {
        $e = Get-ChildItem -LiteralPath $d -Recurse -Filter MpCmdRun.exe -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($e) { $mp = $e.FullName; break }
    }
    if (-not $mp) { Write-Host 'Windows Defender topilmadi.' -ForegroundColor Yellow; return }
    [void](Run-Exe $mp @('-Scan', '-ScanType', '3', '-File', $path.TrimEnd('\')) '')
}

# ================= 2. Oddiy papkalarga saralash =================
function Sort-Flat {
    Header 'BITTADAN PAPKAGA SARALASH (arxivsiz)'
    Write-Host "Hamma rasm bitta papkaga, hamma video bitta papkaga nusxalanadi. Ichma-ich papka bo'lmaydi."
    Write-Host "O'yinlar uchun 3-band bor. Dastur va boshqa fayllar bu yerda olinmaydi."
    Show-Drives
    $src = Ask-Folder 'Qayerdan (masalan D:\)'; if (-not $src) { return }
    $out = Ask-OutFolder 'Qayerga (masalan E:\CHIROYLI)'; if (-not $out) { return }
    if ($out.TrimEnd('\') -ieq $src.TrimEnd('\')) { Write-Host 'Manba va natija bitta papka bo''lmasin.' -ForegroundColor Red; return }
    $used = @{}; $cnt = @{}; $script:fN = 0; $script:fE = 0; $script:fS = $false
    Walk-Tree $src $out | ForEach-Object {
        $f = $_
        if ($f.PSIsContainer -or $script:fS -or $f.Name -eq 'desktop.ini' -or $f.Name -eq 'Thumbs.db' -or $f.Length -eq 0) { return }
        $c = Get-Cat $f.Extension
        if ($c.Flat -eq 'Boshqa' -or $c.Flat -eq 'Dasturlar') { return }
        $dir = Join-Path $out $c.Flat
        if (-not $cnt.ContainsKey($c.Flat)) { [void][IO.Directory]::CreateDirectory($dir); $cnt[$c.Flat] = 0 }
        $name = $f.Name; $i = 2
        while ($used.ContainsKey($c.Flat + '|' + $name.ToLower())) { $name = '{0}_{1}{2}' -f $f.BaseName, $i, $f.Extension; $i++ }
        $used[$c.Flat + '|' + $name.ToLower()] = $true
        $to = Join-Path $dir $name
        $ex = New-Object IO.FileInfo($to)
        if ($ex.Exists -and $ex.Length -eq $f.Length -and [math]::Abs(($ex.LastWriteTimeUtc - $f.LastWriteTimeUtc).TotalSeconds) -le 2) { $cnt[$c.Flat]++; $script:fN++ }
        else {
            if ((Get-FreeBytes $out) -lt ($f.Length + 50MB)) { $script:fS = $true; return }
            try { Copy-Item -LiteralPath $f.FullName -Destination $to -Force -ErrorAction Stop; $cnt[$c.Flat]++; $script:fN++ }
            catch { $script:fE++; Write-Log ('NUSXA xato: ' + $f.FullName) }
        }
        if (($script:fN % 20) -eq 0) { Write-Host ("`r  {0} ta fayl nusxalandi        " -f $script:fN) -NoNewline }
    }
    Write-Host ''
    foreach ($k in ($cnt.Keys | Sort-Object)) { Write-Host ('  {0,-12} {1} ta' -f $k, $cnt[$k]) }
    if ($script:fS) { Write-Host "  TO'XTADI: diskda joy tugadi. Joy ochib qayta kiring - davom etadi." -ForegroundColor Red }
    if ($script:fE -or $script:WalkErr.Count) { Write-Host ("  Nusxalanmadi: {0} fayl, {1} papkaga kirilmadi (logda bor)." -f $script:fE, $script:WalkErr.Count) -ForegroundColor Yellow }
    if (-not $script:fS) { Write-Host "  Tugadi: $out" -ForegroundColor Green }
}

# ================= 3. Har o'yin alohida arxiv =================
function Pack-Games {
    Header "HAR BIR O'YIN YOKI DASTUR BITTA ARXIV"
    Write-Host "Har bir o'yin o'z papkasida tursin. Masalan: D:\Oyinlar\GTA, D:\Oyinlar\CS."
    if (-not (Find-Archiver)) { return }
    $p = Ask-Folder "O'yinlar turgan papka (masalan D:\Oyinlar)"; if (-not $p) { return }
    $out = Ask-OutFolder 'Arxivlar qayerga (masalan E:\Oyin_arxiv)'; if (-not $out) { return }
    $sub = @(Get-ChildItem -LiteralPath $p -Force -ErrorAction SilentlyContinue | Where-Object { $_.PSIsContainer -and $_.FullName.TrimEnd('\') -ine $out.TrimEnd('\') -and $SkipAny -notcontains $_.Name })
    if ($sub.Count -eq 0) { Write-Host 'Ichida papka topilmadi.' -ForegroundColor Yellow; return }
    for ($i = 0; $i -lt $sub.Count; $i++) { Write-Host ('{0,4}. {1}' -f ($i + 1), $sub[$i].Name) }
    foreach ($n in (Parse-Selection (Read-Host 'Raqamlar (999 = hammasi, Enter = orqaga)') $sub.Count)) {
        $g = $sub[$n - 1]; $t = Join-Path $out $g.Name; $ok = $t + '.tayyor'
        if (Test-Path -LiteralPath $ok) { Write-Host ('  {0}: tayyor' -f $g.Name) -ForegroundColor DarkGray; continue }
        Header $g.Name
        Get-ChildItem -LiteralPath $out -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer -and $_.Name.StartsWith($g.Name + '.') -and $_.Name.Substring($g.Name.Length) -match '^\.(part\d+\.)?(rar|zip|7z)(\.\d+)?$' } | Remove-Item -Force -ErrorAction SilentlyContinue
        $a = $script:Arc
        if ($a.Kind -eq '7z') { $v = @('a', $a.Type, '-mx=1', "-v${VolBytes}b", '-y', ($t + $a.Ext), ('.\' + $g.Name)) }
        else { $v = @('a', '-r', '-m1', "-v${VolBytes}b", '-o+', '-y', ($t + $a.Ext), $g.Name) }
        $code = Run-Exe $a.Exe $v $p
        if ($code -eq 0) { Set-Content -LiteralPath $ok -Value 'ok'; Write-Host '  Tayyor.' -ForegroundColor Green } else { Write-Host "  XATO (kod $code)" -ForegroundColor Red }
    }
}

# ================= 4. Bo'laklash =================
function Split-One($f, [bool]$del) {
    $total = [long]$f.Length; $parts = [int][math]::Ceiling($total / $VolBytes)
    Write-Host ("{0}  ({1} -> {2} bo'lak)" -f $f.Name, (Fmt-Size $total), $parts) -ForegroundColor Cyan
    $sum = [long]0
    for ($i = 1; $i -le $parts; $i++) { $x = New-Object IO.FileInfo(('{0}.{1:000}' -f $f.FullName, $i)); if ($x.Exists) { $sum += $x.Length } }
    $sha = [Security.Cryptography.SHA256]::Create(); $in = $null; $o = $null
    try {
        if ($sum -ne $total) {
            if ((Get-FreeBytes $f.FullName) -lt $total) { Write-Host '  Diskda joy yetmaydi.' -ForegroundColor Red; return }
            $buf = New-Object byte[] 8388608; $w = [long]0; $last = -1
            $in = [IO.File]::OpenRead($f.FullName)
            for ($i = 1; $i -le $parts; $i++) {
                $o = [IO.File]::Create(('{0}.{1:000}' -f $f.FullName, $i)); $need = [math]::Min([long]$VolBytes, $total - $w)
                while ($need -gt 0) {
                    $r = $in.Read($buf, 0, [int][math]::Min([long]$buf.Length, $need)); if ($r -le 0) { throw "fayl oxirigacha o'qilmadi" }
                    $o.Write($buf, 0, $r); $need -= $r; $w += $r
                    $pc = [int](100 * $w / $total); if ($pc -ne $last) { $last = $pc; Write-Host ("`r  {0,3}%  bo'lak {1}/{2}   " -f $pc, $i, $parts) -NoNewline }
                }
                $o.Close(); $o = $null
            }
            $in.Close(); $in = $null; Write-Host ''
        }
        $nm = $f.Name -replace '%', '%%'
        $src = @(for ($i = 1; $i -le $parts; $i++) { '"{0}.{1:000}"' -f $nm, $i }) -join '+'
        $bat = "@echo off`r`nchcp 65001 >nul`r`ncd /d `"%~dp0`"`r`ncopy /b $src `"$nm`"`r`npause`r`n"
        [IO.File]::WriteAllText($f.FullName + '__BIRLASHTIRISH.bat', $bat, $Utf8)
        if (-not $del) { Write-Host "  Tayyor." -ForegroundColor Green; return }
        # Aslini o'chirishdan oldin bo'laklar qayta o'qilib, asl bilan solishtiriladi.
        Write-Host "  Bo'laklar asl fayl bilan solishtirilmoqda..."
        $h1 = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash
        $buf = New-Object byte[] 8388608
        for ($i = 1; $i -le $parts; $i++) {
            $in = [IO.File]::OpenRead(('{0}.{1:000}' -f $f.FullName, $i))
            while (($r = $in.Read($buf, 0, $buf.Length)) -gt 0) { [void]$sha.TransformBlock($buf, 0, $r, $null, 0) }
            $in.Close(); $in = $null
        }
        [void]$sha.TransformFinalBlock($buf, 0, 0)
        if (([BitConverter]::ToString($sha.Hash) -replace '-', '') -ieq $h1) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop; Write-Host "  Bir xil. Asl katta fayl o'chirildi." -ForegroundColor Green }
        else { Write-Host "  MOS KELMADI. Asl fayl qoldirildi." -ForegroundColor Red }
    } catch { Write-Host ('  XATO: ' + $_.Exception.Message) -ForegroundColor Red; Write-Log ("BOLAK xato {0}: {1}" -f $f.FullName, $_.Exception.Message) }
    finally { if ($o) { $o.Close() }; if ($in) { $in.Close() } }
}
function Split-Big {
    Header "KATTA FAYLNI TELEGRAM UCHUN BO'LAKLASH"
    Write-Host '1.9 GB dan katta fayllar 1.8 GB dan bo''linadi. Yonida birlashtiradigan .bat paydo bo''ladi.'
    $d = Ask-Folder 'Papka'; if (-not $d) { return }
    $fs = @(Get-ChildItem -LiteralPath $d -Recurse -Force -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer -and $_.Length -gt 1900000000 })
    if ($fs.Count -eq 0) { Write-Host 'Bunday katta fayl yo''q.' -ForegroundColor Green; return }
    foreach ($f in $fs) { Write-Host ('  {0}  {1}' -f $f.FullName, (Fmt-Size $f.Length)) }
    if (-not (Ask-YesNo 'Boshlaymizmi?')) { return }
    $del = Ask-YesNo "Bo'laklar tekshirilgach, asl katta fayllar O'CHIRILSINMI?"
    foreach ($f in $fs) { Split-One $f $del }
}

# ================= 5. Arxivni tekshirish =================
function Test-Archives {
    Header "ARXIVLAR BUTUNLIGINI TEKSHIRISH"
    Write-Host "Har bir arxiv oxirigacha o'qib chiqiladi. Aslini o'chirishdan oldin albatta bajaring."
    if (-not (Find-Archiver)) { return }
    $d = Ask-Folder 'Arxivlar papkasi (masalan D:\SARALASH_D__\Zip)'; if (-not $d) { return }
    $a = @(Get-ChildItem -LiteralPath $d -Force | Where-Object { -not $_.PSIsContainer -and ($_.Name -match '(?i)\.(zip|7z)(\.001)?$' -or $_.Name -match '(?i)\.part0*1\.rar$' -or ($_.Name -match '(?i)\.rar$' -and $_.Name -notmatch '(?i)\.part\d+\.rar$')) })
    if ($a.Count -eq 0) { Write-Host 'Arxiv topilmadi.' -ForegroundColor Yellow; return }
    $res = @()
    foreach ($f in $a) {
        $isRar = $f.Name -match '(?i)\.rar$'
        Header $f.Name
        if (($isRar -and $script:Arc.Exe -match '(?i)7zr\.exe$') -or (-not $isRar -and $script:Arc.Kind -eq 'rar') -or ($f.Name -match '(?i)\.zip' -and $script:Arc.Exe -match '(?i)7zr\.exe$')) { $res += "TEKSHIRILMADI  $($f.Name) (bu tur uchun $(if ($isRar) { 'WinRAR yoki 7-Zip' } else { '7-Zip' }) kerak)"; continue }
        $code = Run-Exe $script:Arc.Exe @('t', '-y', $f.FullName) $d
        $res += $(if ($code -eq 0) { "BUTUN          $($f.Name)" } else { "BUZUQ (kod $code)  $($f.Name)" })
    }
    Header 'NATIJA'
    foreach ($r in $res) { Write-Host "  $r" -ForegroundColor $(if ($r -like 'BUTUN*') { 'Green' } else { 'Red' }); Write-Log "ARXIV TEKSHIRUV $r" }
    $mf = Join-Path (Split-Path $d -Parent) 'MUAMMOLI_fayllar.txt'
    if (Test-Path -LiteralPath $mf) { Write-Host "Arxivga kirmagan fayllar ro'yxati: $mf" -ForegroundColor Yellow }
}

# ================= 6. Ko'chirish =================
function Copy-Robo {
    Header "BOSHQA DISKKA NUSXALASH (davom etadigan)"
    Write-Host "Uzilib qolsa, qayta oching - faqat qolgani nusxalanadi. Asl fayllar joyida qoladi."
    Write-Host "Kabel bilan ulangan telefonga ishlamaydi: unda disk harfi yo'q. Telefonga Explorer orqali tashlang." -ForegroundColor DarkGray
    Show-Drives
    $s = Ask-Folder 'Qayerdan'; if (-not $s) { return }
    $d = Ask-OutFolder 'Qayerga (masalan E:\Zaxira)'; if (-not $d) { return }
    if (($d.TrimEnd('\') + '\').StartsWith(($s.TrimEnd('\') + '\'), [StringComparison]::OrdinalIgnoreCase)) { Write-Host "Natija papkasi manbaning ichida bo'lmasin." -ForegroundColor Red; return }
    $log = Join-Path (Get-UstaDir 'logs') ('nusxalash_{0}.txt' -f (Get-Date -Format 'yyyyMMdd_HHmm'))
    $code = Run-Exe "$env:SystemRoot\System32\robocopy.exe" @($s, $d, '/E', '/COPY:DAT', '/R:1', '/W:1', '/XJ', '/XO', '/ETA', '/TEE', "/UNILOG:$log", '/XD', '$RECYCLE.BIN', 'System Volume Information') ''
    if ($code -lt 8) { Write-Host '  TAYYOR.' -ForegroundColor Green } else { Write-Host "  Ayrim fayllar nusxalanmadi. Log: $log" -ForegroundColor Red }
    Write-Log "NUSXA $s -> $d kod $code"
}

# ================= 8. Takror fayllar =================
function Find-Duplicates {
    Header 'BIR XIL (TAKROR) FAYLLARNI TOPISH'
    Write-Host "Nomi emas, ichi solishtiriladi. Hech narsa o'chirilmaydi - istasangiz _TAKROR papkaga ko'chadi."
    $src = Ask-Folder 'Papka yoki disk'; if (-not $src) { return }
    $tk = Join-Path $src '_TAKROR'
    $by = @{}; $script:dN = 0
    Walk-Tree $src $tk | ForEach-Object {
        if ($_.PSIsContainer -or $_.Length -lt 100KB) { return }
        $c = Get-Cat $_.Extension
        # Dastur va o'yin fayllariga tegilmaydi: takror bo'lsa ham ularga kerak.
        if ($c.Flat -eq 'Boshqa' -or $c.Flat -eq 'Dasturlar') { return }
        $script:dN++; if (($script:dN % 200) -eq 0) { Write-Host ("`r  {0} ta fayl ko'rildi     " -f $script:dN) -NoNewline }
        $k = [long]$_.Length
        if (-not $by.ContainsKey($k)) { $by[$k] = New-Object System.Collections.Generic.List[string] }
        $by[$k].Add($_.FullName)
    }
    Write-Host ''
    $dups = New-Object System.Collections.Generic.List[object]; $save = [double]0
    $keys = @($by.Keys | Where-Object { $by[$_].Count -gt 1 }); $j = 0
    foreach ($k in $keys) {
        $j++; Write-Host ("`r  Solishtirilmoqda: {0}%     " -f [int](100 * $j / $keys.Count)) -NoNewline
        $seen = @{}
        foreach ($p in ($by[$k] | Sort-Object { $_.Length }, { $_ })) {
            $h = ''; try { $h = (Get-FileHash -LiteralPath $p -Algorithm SHA256 -ErrorAction Stop).Hash } catch {}
            if (-not $h) { continue }
            if ($seen.ContainsKey($h)) { $dups.Add(@{ Dup = $p; Orig = $seen[$h] }); $save += $k } else { $seen[$h] = $p }
        }
    }
    Write-Host ''
    if ($dups.Count -eq 0) { Write-Host 'Takror fayl topilmadi.' -ForegroundColor Green; return }
    $rep = Join-Path (Get-UstaDir 'reports') ('takrorlar_{0}.txt' -f (Get-Date -Format 'yyyyMMdd_HHmm'))
    Set-Content -LiteralPath $rep -Value @($dups | ForEach-Object { $_.Dup + '   ==   ' + $_.Orig }) -Encoding UTF8
    Write-Host ("  {0} ta takror, {1} joy. Ro'yxat: {2}" -f $dups.Count, (Fmt-Size $save), $rep) -ForegroundColor Yellow
    if (-not (Ask-YesNo "Takrorlarni _TAKROR papkasiga ko'chiraymi? (har biridan bittasi joyida qoladi, 7-band bilan qaytadi)")) { return }
    $n = 0; foreach ($x in $dups) { if (Move-ToQuarantine $x.Dup $tk) { $n++ } }
    Write-Host "  Ko'chirildi: $n. Hammasi joyida ekaniga ishonsangiz, $tk papkasini o'zingiz o'chiring." -ForegroundColor Green
}

while ($true) {
    Header 'FAYLLAR'
    Write-Host '  1. Saralab arxivlash (rasm, video, audio... Telegramga mos bo''laklar)'
    Write-Host '  2. Bittadan papkaga saralash (arxivsiz, ichma-ich papkasiz)'
    Write-Host "  3. Har bir o'yin yoki dastur bitta arxiv"
    Write-Host "  4. Katta faylni 2 GB dan kichik bo'laklash"
    Write-Host '  5. Arxiv buzilmaganini tekshirish'
    Write-Host '  6. Boshqa diskka nusxalash (uzilsa davom etadi)'
    Write-Host '  7. Karantin yoki _TAKROR dan joyiga qaytarish'
    Write-Host '  8. Takror fayllarni topish'
    Write-Host '  0. Orqaga'
    $c = ([string](Read-Host 'Tanlang')).Trim()
    switch ($c) {
        '1' { Sort-Archive }
        '2' { Sort-Flat }
        '3' { Pack-Games }
        '4' { Split-Big }
        '5' { Test-Archives }
        '6' { Copy-Robo }
        '7' { $k = Ask-Folder 'Karantin papkasi (ichida ROYXAT.txt bor)'; if ($k) { Restore-Quarantine $k } }
        '8' { Find-Duplicates }
        '0' { exit 0 }
        '' { exit 0 }
        default { Write-Host "Noto'g'ri tanlov." -ForegroundColor Red }
    }
    Pause-Enter
}
