# Read-only setup checks. No passwords, network settings or firewall rules are changed.
$ErrorActionPreference = 'Stop'

function Assert-PrivateServe($Config) {
    foreach ($entry in $Config.AllowFunnel.PSObject.Properties) {
        if (!$entry.Value) { continue }
        $port = ($entry.Name -split ':')[-1]
        $target = [string]$Config.TCP.$port.TCPForward
        if ($port -eq '8443' -or $target -in @('127.0.0.1:21118', 'localhost:21118', '[::1]:21118')) {
            throw 'Public Funnel is enabled for port 8443 or the RustDesk listener. Use private Serve only.'
        }
    }
    foreach ($child in $Config.Foreground.PSObject.Properties) {
        if ($child.Value.TCP.PSObject.Properties.Name -contains '8443') {
            throw 'A temporary service uses port 8443. Check its owner before changing it.'
        }
        Assert-PrivateServe $child.Value
    }
}

function Get-HomePcName($Status, $Serve) {
    if ($Status.BackendState -ne 'Running' -or !$Status.Self.Online) {
        throw 'Connect Tailscale on this PC first.'
    }
    $name = ([string]$Status.Self.DNSName).TrimEnd('.').ToLowerInvariant()
    if ($name -cnotmatch '\A(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.){2}ts\.net\z') {
        throw 'Enable MagicDNS and verify the Tailscale name for this PC.'
    }
    Assert-PrivateServe $Serve
    $rule = $Serve.TCP.'8443'
    if (!$rule -or $rule.TCPForward -ne '127.0.0.1:21118' -or
        ([string]$rule.TerminateTLS).TrimEnd('.') -ne $name -or
        $rule.ProxyProtocol -or $rule.HTTP -or $rule.HTTPS) {
        throw 'Check the private TLS forwarding rule for port 8443 in HOMEPC.md.'
    }
    return $name
}

$tailscale = Join-Path $env:ProgramFiles 'Tailscale\tailscale.exe'
if (!(Test-Path -LiteralPath $tailscale)) { throw 'Install Tailscale for Windows first.' }
$status = & $tailscale status --json --peers=false | ConvertFrom-Json
if ($LASTEXITCODE -ne 0) { throw 'Could not read Tailscale status.' }
$serve = & $tailscale serve status --json | ConvertFrom-Json
if ($LASTEXITCODE -ne 0) { throw 'Could not read Tailscale Serve status.' }
$name = Get-HomePcName $status $serve
$listener = Get-NetTCPConnection -LocalPort 21118 -State Listen -ErrorAction SilentlyContinue |
    Where-Object { $_.LocalAddress -in @('::', '0.0.0.0', '127.0.0.1') }
if (!$listener) { throw 'Install RustDesk and enable Direct IP access on port 21118.' }
foreach ($endpoint in $listener) {
    if ((Get-Process -Id $endpoint.OwningProcess).ProcessName -ne 'rustdesk') {
        throw 'Port 21118 belongs to another program. Check it before pairing.'
    }
}
Write-Host "Home PC name  $name"
Write-Host 'Check your RustDesk whitelist, firewall and Tailscale access rules separately.'
$qr = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'qrcode.js') -Raw -Encoding UTF8
$page = Join-Path ([IO.Path]::GetTempPath()) ("HomePC-" + [guid]::NewGuid() + ".html")
@"
<!doctype html>
<html lang="en"><meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'">
<title>Pair Home PC</title>
<style>
body{margin:0;min-height:100vh;display:grid;place-items:center;background:#eef5f0;color:#0b3039;font:17px/1.45 'Segoe UI',sans-serif}
main{padding:32px;text-align:center;background:white;border-radius:28px;width:min(480px,80vw)}
small{color:#06675e;font-size:14px;font-weight:700;letter-spacing:2px}
h1{margin:8px 0;font-size:32px}p{margin:10px 0}strong{display:block;overflow-wrap:anywhere;color:#06675e;font-size:22px}
svg{max-width:100%;height:auto}footer{margin-top:20px;color:#476464;font-size:15px}
</style>
<main><small>HOME PC</small><h1>Pair your iPhone</h1>
<p>Tap the QR icon in Home PC and scan here.</p>
<div id="code"></div><strong>$name</strong>
<p>Check the name on your iPhone before you connect.</p>
<footer>This code contains only this PC's Tailscale name. Enter the RustDesk password on your iPhone.</footer></main>
<script>
$qr
const pairing = qrcode(0,'M');
pairing.addData('homepc-v1:$name');
pairing.make();
document.getElementById('code').innerHTML=pairing.createSvgTag(7,28);
</script></html>
"@ | Set-Content -LiteralPath $page -Encoding UTF8
Write-Host "Local pairing page  $page"
Start-Process -FilePath $page
