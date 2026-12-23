# internet.ps1 - Internet va tarmoq muammolarini tekshirish va tuzatish.

function Get-ActiveAdapters {
    try { return @(Get-NetAdapter -Physical -ErrorAction Stop | Where-Object { [string]$_.Status -eq 'Up' }) } catch { return @() }
}

function Quick-Test {
    Header 'Tezkor tarmoq tekshiruvi'
    $ads = @()
    try { $ads = @(Get-NetAdapter -Physical -ErrorAction Stop) } catch {}
    foreach ($a in $ads) { Write-Host ('  {0,-22} {1,-13} {2}' -f (Cut $a.Name 22), $a.Status, (Cut $a.InterfaceDescription 40)) }
    $cfg = $null
    try { $cfg = Get-NetIPConfiguration -ErrorAction Stop | Where-Object { $_.IPv4DefaultGateway } | Select-Object -First 1 } catch {}
    Write-Host ''
    if (-not $cfg) {
        Write-Host "  [XATO] Router (shlyuz) yo'q: kabel/Wi-Fi ulanmagan yoki IP olinmagan." -ForegroundColor Red
        $apipa = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -like '169.254.*' })
        if ($apipa.Count -gt 0) { Write-Host '  169.254.x.x manzil: router IP bermayapti (DHCP). Routerni qayta yoqing yoki "To''liq tiklash" ni bajaring.' -ForegroundColor Yellow }
        return
    }
    $ip = ($cfg.IPv4Address | Select-Object -First 1).IPAddress
    $gw = ($cfg.IPv4DefaultGateway | Select-Object -First 1).NextHop
    $dns = (@($cfg.DNSServer | Where-Object { $_.AddressFamily -eq 2 } | ForEach-Object { $_.ServerAddresses }) -join ', ')
    Write-Host "  Adapter: $($cfg.InterfaceAlias)   IP: $ip   Router: $gw   DNS: $dns"
    $steps = @(
        @{ N = 'Router'; T = { Test-Connection -ComputerName $gw -Count 2 -Quiet -ErrorAction SilentlyContinue } },
        @{ N = 'Internet (1.1.1.1)'; T = { Test-Connection -ComputerName 1.1.1.1 -Count 2 -Quiet -ErrorAction SilentlyContinue } },
        @{ N = 'DNS (google.com)'; T = { try { [void][System.Net.Dns]::GetHostAddresses('www.google.com'); $true } catch { $false } } },
        @{ N = 'Sayt (HTTP)'; T = { try { $r = Invoke-WebRequest 'http://www.msftconnecttest.com/connecttest.txt' -UseBasicParsing -TimeoutSec 8 -ErrorAction Stop; $r.Content -match 'Microsoft Connect Test' } catch { $false } } }
    )
    foreach ($s in $steps) {
        $ok = [bool](& $s.T)
        if ($ok) { Write-Host ('  [ OK ] ' + $s.N) -ForegroundColor Green } else { Write-Host ('  [XATO] ' + $s.N) -ForegroundColor Red }
        Write-Log ("NET {0}: {1}" -f $s.N, $ok)
    }
    Write-Host ''
    Write-Host '  Tahlil: Router XATO = kabel/Wi-Fi yoki router. Internet XATO = provayder/router.' -ForegroundColor DarkGray
    Write-Host '          DNS XATO = 4-band (DNS 1.1.1.1). Faqat Sayt XATO = proxy/firewall -> 3 (To''liq tiklash).' -ForegroundColor DarkGray
    $px = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction SilentlyContinue
    if ($px -and $px.ProxyEnable -eq 1) { Write-Host ("  Diqqat: proxy yoqilgan: {0}  (virus yoki eski sozlama bo'lishi mumkin)" -f $px.ProxyServer) -ForegroundColor Yellow }
}

function Flush-Dns {
    try { Clear-DnsClientCache -ErrorAction Stop } catch { & ipconfig /flushdns | Out-Host }
    Show-Result $true 'DNS kesh tozalandi' ''
}

function Full-Reset {
    if (-not (Require-Admin)) { return }
    Header "To'liq tarmoq tiklash"
    Write-Host "Bajariladi: Winsock va TCP/IP reset, DNS kesh, proxy o'chirish, IP yangilash."
    Write-Host "Statik IP qo'lda yozilgan bo'lsa, u o'chib ketishi mumkin - avval yozib oling!" -ForegroundColor Yellow
    if (-not (Ask-YesNo 'Davom etamizmi?')) { return }
    Write-Log 'NET full reset'
    & netsh winsock reset | Out-Host
    & netsh int ip reset | Out-Host
    & netsh winhttp reset proxy | Out-Host
    try {
        Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -Name ProxyEnable -Value 0 -ErrorAction Stop
        Write-Host 'Brauzer proxy o''chirildi.' -ForegroundColor Green
    } catch {}
    Flush-Dns
    & ipconfig /release | Out-Null
    & ipconfig /renew | Out-Host
    Write-Host ''
    Write-Host 'Tayyor. Kompyuterni QAYTA YOQISH kerak.' -ForegroundColor Cyan
    if (Ask-YesNo 'Hozir qayta yoqaymi?') { Restart-Computer -Force }
}

function Set-Dns([bool]$auto) {
    if (-not (Require-Admin)) { return }
    $ads = Get-ActiveAdapters
    if ($ads.Count -eq 0) { Write-Host 'Ulangan adapter yo''q.' -ForegroundColor Red; return }
    foreach ($a in $ads) {
        try {
            if ($auto) { Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ResetServerAddresses -ErrorAction Stop }
            else { Set-DnsClientServerAddress -InterfaceIndex $a.ifIndex -ServerAddresses @('1.1.1.1', '8.8.8.8') -ErrorAction Stop }
            Show-Result $true ("{0}: DNS {1}" -f $a.Name, $(if ($auto) { 'avtomatik' } else { '1.1.1.1, 8.8.8.8' })) ''
        } catch { Show-Result $false '' ("{0}: {1}" -f $a.Name, $_.Exception.Message) }
    }
    Flush-Dns
}

function Get-WifiProfiles {
    # netsh export XML - Windows tili qanday bo'lishidan qat'i nazar ishlaydi.
    $tmp = Join-Path $env:TEMP ('usta_wifi_' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp -Force | Out-Null
    & netsh wlan export profile key=clear folder="$tmp" | Out-Null
    $list = @()
    foreach ($f in @(Get-ChildItem -LiteralPath $tmp -Filter *.xml -ErrorAction SilentlyContinue)) {
        try {
            [xml]$x = Get-Content -LiteralPath $f.FullName -Raw
            $name = $x.WLANProfile.name
            $key = $x.WLANProfile.MSM.security.sharedKey.keyMaterial
            $auth = $x.WLANProfile.MSM.security.authEncryption.authentication
            $list += [pscustomobject]@{ Name = [string]$name; Key = [string]$key; Auth = [string]$auth }
        } catch {}
    }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    return @($list | Sort-Object Name)
}

function Show-WifiPasswords {
    Header 'Saqlangan Wi-Fi parollari'
    Write-Host "Faqat kompyuter egasining ruxsati bilan ishlating." -ForegroundColor Yellow
    $l = Get-WifiProfiles
    if ($l.Count -eq 0) { Write-Host "Saqlangan Wi-Fi profili yo'q (yoki Wi-Fi adapteri yo'q)."; return }
    foreach ($p in $l) {
        $k = $p.Key; if (-not $k) { $k = '(parolsiz yoki korporativ)' }
        Write-Host ('  {0,-32} {1}' -f (Cut $p.Name 32), $k)
    }
    Write-Log 'NET wifi parollar ko''rildi'
}

function Show-Ports {
    Header 'Tarmoq ma''lumotlari (ipconfig /all)'
    & ipconfig /all | Out-Host
}

function Speed-Test {
    Header 'Yuklab olish tezligini sinash (~25 MB)'
    $url = 'https://speed.cloudflare.com/__down?bytes=25000000'
    $dst = Join-Path $env:TEMP 'usta_speed.bin'
    try {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $wc = New-Object System.Net.WebClient
        $wc.DownloadFile($url, $dst)
        $sw.Stop()
        $mb = (Get-Item -LiteralPath $dst).Length / 1MB
        $mbps = [math]::Round(($mb * 8) / $sw.Elapsed.TotalSeconds, 1)
        Write-Host ("  {0:N1} MB {1:N1} soniyada = taxminan {2} Mbit/s" -f $mb, $sw.Elapsed.TotalSeconds, $mbps) -ForegroundColor Green
        Write-Log "NET tezlik: $mbps Mbit/s"
    } catch { Write-Host ('  Xato: ' + $_.Exception.Message) -ForegroundColor Red }
    Remove-Item -LiteralPath $dst -Force -ErrorAction SilentlyContinue
}

while ($true) {
    Header 'INTERNET VA TARMOQ'
    Write-Host '  1. Tezkor tekshiruv (router, internet, DNS, sayt, proxy)'
    Write-Host '  2. DNS keshini tozalash'
    Write-Host "  3. To'liq tiklash (Winsock, TCP/IP, proxy, IP yangilash)"
    Write-Host "  4. DNS ni 1.1.1.1 / 8.8.8.8 ga o'rnatish"
    Write-Host '  5. DNS ni avtomatikka qaytarish'
    Write-Host "  6. Saqlangan Wi-Fi parollarini ko'rish (faqat shu kompyuterdagilar)"
    Write-Host '  7. Internet tezligini sinash'
    Write-Host "  8. To'liq tarmoq ma'lumoti (ipconfig /all)"
    Write-Host '  9. Windows tarmoq muammolarini aniqlash ustasini ochish'
    Write-Host '  0. Orqaga'
    $c = Read-Host 'Tanlang'
    switch ($c) {
        '1' { Quick-Test }
        '2' { Flush-Dns }
        '3' { Full-Reset }
        '4' { Set-Dns $false }
        '5' { Set-Dns $true }
        '6' { Show-WifiPasswords }
        '7' { Speed-Test }
        '8' { Show-Ports }
        '9' { Start-Process 'msdt.exe' -ArgumentList '/id NetworkDiagnosticsNetworkAdapter' -ErrorAction SilentlyContinue }
        '0' { exit 0 }
        '' { exit 0 }
        default { Write-Host "Noto'g'ri tanlov." -ForegroundColor Red }
    }
    Pause-Enter
}
