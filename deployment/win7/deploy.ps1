# One-click deployment candidate; actual Win7 and TCP 445 still unverified.
# Verify the outer ZIP first. Internal manifest checks completeness, not authenticity.
# No firewall, native SMB or persistent execution-policy changes.
param(
    [string]$Root = 'C:\Samba',
    [string]$ResearchPasswordFile = '',
    [int]$ResearchPort = 445
)
$ErrorActionPreference = 'Stop'
$script = $MyInvocation.MyCommand.Path
$here = Split-Path -Parent $script
$bundle = Split-Path -Parent $here
$powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$research = $env:GITHUB_ACTIONS -eq 'true' -and $env:RUNNER_ENVIRONMENT -eq 'github-hosted' -and $env:RUNNER_OS -eq 'Windows'
$testMode = $ResearchPort -ne 445 -or $ResearchPasswordFile
if ($testMode -and (-not $research -or $ResearchPort -ne 1445 -or -not $ResearchPasswordFile)) { throw 'Research overrides are hosted CI only' }
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    if ($testMode -or $Root -ne 'C:\Samba') { throw 'Run elevated for non-default parameters' }
    $p = Start-Process -FilePath $powershell -Verb RunAs -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',('"{0}"' -f $script)) -Wait -PassThru
    exit $p.ExitCode
}
if ([IntPtr]::Size -ne 8) { throw '64-bit Windows PowerShell required' }
if (-not $testMode) {
    $answer = Read-Host "Install directory [$Root]"
    if ($answer) { $Root = $answer }
}
$Root = [IO.Path]::GetFullPath($Root).TrimEnd('\')
if (Test-Path -LiteralPath $Root) { throw 'Installation root already exists; do not overwrite' }
if (Get-Service Samba -ErrorAction SilentlyContinue) { throw 'Existing Samba service' }
foreach ($name in @('smbshare','smbguest')) {
    if (Get-WmiObject Win32_UserAccount -Filter "LocalAccount=True AND Name='$name'" -ErrorAction Stop) { throw "Existing account: $name" }
}
if (@([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object {$_.Port -eq $ResearchPort}).Count -gt 0) {
    throw "TCP $ResearchPort is occupied. No installation or native SMB changes performed."
}
function Hash-File([string]$path) {
    $sha = [Security.Cryptography.SHA256]::Create()
    $stream = [IO.File]::OpenRead($path)
    try { ([BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-','').ToLowerInvariant() }
    finally { $stream.Dispose(); $sha.Dispose() }
}
$manifest = Join-Path $bundle 'SHA256SUMS'
$lines = @(Get-Content -LiteralPath $manifest | Where-Object {$_ -match '^[a-fA-F0-9]{64}  setup-x86_64\.exe$'})
if ($lines.Count -ne 1) { throw 'Missing exact Setup manifest entry' }
$setupHash = $lines[0].Substring(0,64)
$manifestHash = Hash-File $manifest
if (-not $testMode) {
    Write-Host "Install root: $Root"
    Write-Host 'Creates dedicated local smbshare/smbguest accounts and manual LocalSystem Samba service.'
    Write-Host 'Initial network exposure: loopback only. No firewall or native SMB changes.'
    Write-Host 'Set your own Samba password when prompted. Login name: root.'
    if ((Read-Host 'Type YES to install, configure and start') -cne 'YES') { exit 1 }
}
$manager = Join-Path $here 'manage.ps1'
foreach ($action in @('Install','Configure','Start')) {
    $arguments = @('-NoProfile','-ExecutionPolicy','Bypass','-File',$manager,'-Action',$action,'-Root',$Root,'-Bundle',$bundle,'-SetupSha256',$setupHash,'-ManifestSha256',$manifestHash)
    if ($testMode) {
        $arguments += @('-ResearchPort',[string]$ResearchPort)
        if ($action -eq 'Configure') { $arguments += @('-ResearchPasswordFile',$ResearchPasswordFile) }
    }
    & $powershell @arguments
    if ($LASTEXITCODE -ne 0) { throw "Deployment failed at $action. Existing partial state retained; no automatic destructive cleanup." }
}
Write-Host 'One-click deployment PASS'
Write-Host "Share: $Root\smb; login: root; default network access: loopback only."
Write-Host ("Management: {0}; use -Root {1} for custom root." -f $here,$Root)
