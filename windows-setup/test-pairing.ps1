#Requires -Version 7.0
# Run npm ci --prefix windows-setup/test --ignore-scripts first.
param(
    [Parameter(Mandatory)][string]$OutputPath,
    [string]$AppQrPath
)
$ErrorActionPreference = 'Stop'
$helper = Join-Path $PSScriptRoot 'Pair-HomePC.ps1'
$fakeStatus = @{ BackendState = 'Running'; Self = @{ Online = $true; DNSName = 'ATLAS.tail123.ts.net.' } }
$rule = @{ TCPForward = '127.0.0.1:21118'; TerminateTLS = 'atlas.tail123.ts.net' }
$fakeServe = @{ TCP = @{ '8443' = $rule } }
$fakeApp = 'rustdesk'
$listen = $true

# Redirect just the helper's CLI lookup, leaving normal output and QR generation intact.
function Join-Path($Path, $ChildPath) {
    if ($ChildPath -eq 'Tailscale\tailscale.exe') { return "$PSScriptRoot/test/fake-tailscale.ps1" }
    Microsoft.PowerShell.Management\Join-Path $Path $ChildPath
}

function Get-NetTCPConnection($LocalPort, $State) {
    if ($LocalPort -ne 21118 -or $State -ne 'Listen') { throw 'Unexpected listener query.' }
    if ($listen) { [pscustomobject]@{ LocalAddress = '::'; OwningProcess = 42 } }
}

function Get-Process($Id) {
    if ($Id -ne 42) { throw 'Unexpected process query.' }
    [pscustomobject]@{ ProcessName = $fakeApp }
}

function Start-Process($FilePath) {
    # Return the generated file instead of launching a browser.
    return $FilePath
}

function Assert-Rejected($Reason) {
    try {
        & $helper
    } catch {
        if (!$_.Exception.Message.StartsWith($Reason)) { throw }
        return
    }
    throw "Expected rejection beginning with '$Reason'."
}

$fakeStatus.Self.Online = $false
Assert-Rejected 'Connect Tailscale'
$fakeStatus.Self.Online = $true
$fakeStatus.Self.DNSName = 'atlas.tail123.ts.net.evil'
Assert-Rejected 'Enable MagicDNS'
$fakeStatus.Self.DNSName = 'ATLAS.tail123.ts.net.'
$rule.TCPForward = '192.168.1.5:21118'
Assert-Rejected 'Check the private TLS'
$rule.TCPForward = '127.0.0.1:21118'
$rule.TerminateTLS = 'other.tail123.ts.net'
Assert-Rejected 'Check the private TLS'
$rule.TerminateTLS = 'atlas.tail123.ts.net'
$rule.ProxyProtocol = 2
Assert-Rejected 'Check the private TLS'
$rule.ProxyProtocol = 0
$rule.HTTP = $true
Assert-Rejected 'Check the private TLS'
$rule.HTTP = $false
$rule.HTTPS = $true
Assert-Rejected 'Check the private TLS'
$rule.HTTPS = $false
$funnel = @{ 'atlas.tail123.ts.net:8443' = $true }
$fakeServe.AllowFunnel = $funnel
Assert-Rejected 'Public Funnel'
$fakeServe.AllowFunnel = @{ 'atlas.tail123.ts.net:443' = $true }
$fakeServe.TCP.'443' = @{ TCPForward = '127.0.0.1:21118' }
Assert-Rejected 'Public Funnel'
$fakeServe.TCP.Remove('443')
$fakeServe.Remove('AllowFunnel')
$fakeServe.Foreground = @{ 'sample' = @{ AllowFunnel = $funnel } }
Assert-Rejected 'Public Funnel'
$fakeServe.Foreground = @{ 'sample' = @{ Foreground = $fakeServe.Foreground } }
Assert-Rejected 'Public Funnel'
$fakeServe.Foreground = @{ 'sample' = @{ TCP = @{ '8443' = @{} } } }
Assert-Rejected 'A temporary service'
$fakeServe.Foreground = @{ 'sample' = @{ Foreground = $fakeServe.Foreground } }
Assert-Rejected 'A temporary service'
$fakeServe.Foreground = @{ 'sample' = @{ TCP = @{ '9220' = @{} } } }
$listen = $false
Assert-Rejected 'Install RustDesk'
$listen = $true
$fakeApp = 'another-program'
Assert-Rejected 'Port 21118 belongs'
$fakeApp = 'rustdesk'
$generatedPage = & $helper
node "$PSScriptRoot/test/decode.cjs" $generatedPage $OutputPath $AppQrPath
if ($LASTEXITCODE -ne 0) { throw 'Pairing QR decoding failed.' }
Write-Host 'Passed 15 configuration rejections and decoded the generated pairing QR.'
