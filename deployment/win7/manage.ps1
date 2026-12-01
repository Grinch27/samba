# Win7 SP1 x64 managed-deployment candidate; validate with disposable Runner.
# No default password, automatic service registration, firewall or LanmanServer changes.
# Install into a new local NTFS root. Upgrade/recovery of partial configuration remains open.
# Uninstall removes only the native Samba package and service, preserving data and account SIDs.
param(
    [Parameter(Mandatory=$true)]
    [ValidateSet('Install','Configure','Start','Stop','Password','Uninstall')]
    [string]$Action,
    [string]$Root = 'C:\Samba',
    [string]$Bundle = '',
    [string]$SetupSha256 = '',
    [string]$ManifestSha256 = '',
    [string]$ResearchPasswordFile = '',
    [int]$ResearchPort = 445
)
$ErrorActionPreference = 'Stop'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Run as administrator' }
if ([IntPtr]::Size -ne 8) { throw 'Use 64-bit Windows PowerShell' }
$Root = [IO.Path]::GetFullPath($Root).TrimEnd('\')
if ($Root -notmatch '^[A-Za-z]:\\[^\\]+') { throw 'A dedicated local install root is required' }
$drive = New-Object IO.DriveInfo([IO.Path]::GetPathRoot($Root))
if ($drive.DriveType -ne 'Fixed' -or $drive.DriveFormat -ne 'NTFS') { throw 'Use local NTFS' }
$research = $env:GITHUB_ACTIONS -eq 'true' -and $env:RUNNER_ENVIRONMENT -eq 'github-hosted' -and $env:RUNNER_OS -eq 'Windows'
if ($ResearchPort -ne 445 -or $ResearchPasswordFile) {
    if (-not $research -or -not $Root.StartsWith(([IO.Path]::GetFullPath($env:RUNNER_TEMP).TrimEnd('\') + '\'),[StringComparison]::OrdinalIgnoreCase) -or $ResearchPort -ne 1445) { throw 'Research override outside disposable runner' }
}
$parent = Split-Path -Parent $Root
while ($parent) {
    $item = Get-Item -LiteralPath $parent -Force
    if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Reparse-point install ancestor refused' }
    $next = Split-Path -Parent $parent
    if ($next -eq $parent) { break }
    $parent = $next
}
$svc = Join-Path $Root 'bin\cygrunsrv.exe'
$work = Join-Path $Root 'etc\samba\manager'
$serviceName = 'Samba'
function Invoke-Checked([string]$Exe,[string[]]$Arguments) {
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Exe failed ($LASTEXITCODE)" }
}
function Hash-File([string]$Path) {
    $sha = [Security.Cryptography.SHA256]::Create()
    $stream = [IO.File]::OpenRead($Path)
    try { return ([BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-','').ToLowerInvariant() }
    finally { $stream.Dispose(); $sha.Dispose() }
}
function Set-ProtectedDirectory([string]$Path,[string]$ShareSid = '',[string]$GuestSid = '',[switch]$ReadUsers) {
    $acl = New-Object Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true,$false)
    foreach ($sid in @('S-1-5-18','S-1-5-32-544')) {
        $identity = New-Object Security.Principal.SecurityIdentifier($sid)
        $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($identity,'FullControl','ContainerInherit,ObjectInherit','None','Allow')))
    }
    if ($ReadUsers) {
        $identity = New-Object Security.Principal.SecurityIdentifier('S-1-5-32-545')
        $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($identity,'ReadAndExecute','ContainerInherit,ObjectInherit','None','Allow')))
    }
    if ($ShareSid) {
        $identity = New-Object Security.Principal.SecurityIdentifier($ShareSid)
        $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($identity,'Modify','ContainerInherit,ObjectInherit','None','Allow')))
    }
    if ($GuestSid) {
        $identity = New-Object Security.Principal.SecurityIdentifier($GuestSid)
        $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($identity,'FullControl','ContainerInherit,ObjectInherit','None','Deny')))
    }
    $acl.SetOwner((New-Object Security.Principal.SecurityIdentifier('S-1-5-32-544')))
    Set-Acl -LiteralPath $Path -AclObject $acl
    if ($ShareSid) { Invoke-Checked 'icacls.exe' @($Path,'/setowner',('*'+$ShareSid)) | Out-Null }
}
function Assert-Root {
    if (-not (Test-Path -LiteralPath (Join-Path $Root 'etc\setup\installed.db'))) { throw 'Not a native Setup installation' }
    foreach ($path in @($Root,$work,(Join-Path $Root 'etc\samba'),(Join-Path $Root 'bin'))) {
        if ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Reparse point refused: $path" }
    }
}
function Find-Account([string]$Name) {
    Get-WmiObject Win32_UserAccount -Filter "LocalAccount=True AND Name='$Name'" -ErrorAction Stop
}
function New-Account([string]$Name,[bool]$Disabled) {
    if (Find-Account $Name) { throw "Account already exists: $Name" }
    $computer = [ADSI]("WinNT://" + $env:COMPUTERNAME + ",computer")
    $user = $computer.Create('user',$Name)
    $secret = 'aA1!' + [Guid]::NewGuid().ToString('N') + [Guid]::NewGuid().ToString('N')
    [void]$user.SetPassword($secret)
    [void]$user.SetInfo()
    $secret = $null
    $user = [ADSI]("WinNT://" + $env:COMPUTERNAME + "/" + $Name + ",user")
    $user.AccountDisabled = $Disabled
    [void]$user.SetInfo()
    $native = @(Find-Account $Name)
    if ($native.Count -ne 1 -or [bool]$native[0].Disabled -ne $Disabled) { throw "Unexpected account state: $Name" }
    $sid = [string]$native[0].SID
    if ($sid -notmatch '^S-1-5-21-\d+-\d+-\d+-\d+$') { throw "Unexpected SID format for $Name" }
    $resolved = (New-Object Security.Principal.NTAccount($env:COMPUTERNAME,$Name)).Translate([Security.Principal.SecurityIdentifier]).Value
    if ($resolved -ne $sid) { throw "SID resolution mismatch for $Name" }
    Write-Host "Dedicated local account identity verified: $Name"
    return $sid
}
function Assert-Service {
    $native = Get-WmiObject Win32_Service -Filter "Name='$serviceName'"
    if (-not $native -or $native.StartName -ne 'LocalSystem' -or $native.StartMode -ne 'Manual') { throw 'Expected manual LocalSystem Samba service' }
    if ($native.PathName.Trim('"') -ne $svc) { throw 'Service points at a different installation' }
    $ids = @(Get-Content -LiteralPath (Join-Path $work 'identity.txt'))
    if ($ids.Count -ne 2 -or (Find-Account 'smbshare').SID -ne $ids[0] -or (Find-Account 'smbguest').SID -ne $ids[1]) { throw 'Account SID mismatch' }
}
function Stop-Samba {
    Assert-Service
    if ((Get-Service -Name $serviceName).Status -ne 'Stopped') { Invoke-Checked $svc @('-E',$serviceName) }
    (Get-Service -Name $serviceName).WaitForStatus('Stopped',[TimeSpan]::FromSeconds(30))
}
function Wait-Marker([string]$Name) {
    $deadline = [DateTime]::UtcNow.AddSeconds(45)
    while (-not (Test-Path -LiteralPath (Join-Path $work $Name))) {
        if ([DateTime]::UtcNow -ge $deadline -or (Get-Service -Name $serviceName).Status -eq 'Stopped') { throw "Service marker not reached: $Name" }
        Start-Sleep -Seconds 1
    }
}
function Read-Secret {
    if ($ResearchPasswordFile) { return [IO.File]::ReadAllText($ResearchPasswordFile).TrimEnd([char[]]@([char]13,[char]10)) }
    $a = Read-Host 'New Samba password' -AsSecureString
    $b = Read-Host 'Repeat Samba password' -AsSecureString
    $p1 = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($a)
    $p2 = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($b)
    try {
        $s1 = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($p1)
        $s2 = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($p2)
        if ($s1 -cne $s2) { throw 'Passwords differ' }
        return $s1
    } finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($p1)
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($p2)
    }
}
function Set-SambaPassword {
    Stop-Samba
    $secret = Read-Secret
    if (-not $secret -or $secret.IndexOfAny([char[]]@([char]0,[char]10,[char]13)) -ge 0) { throw 'Empty or multiline password refused' }
    $pending = Join-Path $work 'password.pending'
    $mode = Join-Path $work 'password-only'
    $ready = Join-Path $work 'password-ready'
    foreach ($file in @($pending,$mode,$ready)) {
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
    }
    try {
        [IO.File]::WriteAllText($pending,$secret+[char]10,(New-Object Text.UTF8Encoding($false)))
        $secret = $null
        New-Item -ItemType File -Path $mode | Out-Null
        Invoke-Checked $svc @('-S',$serviceName)
        Wait-Marker 'password-ready'
    } finally {
        try { Stop-Samba } finally {
            foreach ($file in @($pending,$mode,$ready)) {
                if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
            }
        }
    }
    if (-not (Test-Path -LiteralPath (Join-Path $Root 'var\lib\samba\private\passdb.tdb'))) { throw 'Password database missing' }
    Write-Host 'Password operation PASS; service remains stopped'
}
function Assert-Bundle {
    if (-not $Bundle -or $ManifestSha256 -notmatch '^[0-9a-fA-F]{64}$') { throw 'Verified bundle and expected manifest SHA-256 required' }
    $base = [IO.Path]::GetFullPath($Bundle).TrimEnd('\')
    if ($Root -eq $base -or $Root.StartsWith($base+'\',[StringComparison]::OrdinalIgnoreCase) -or $base.StartsWith($Root+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Bundle and installation root must be independent' }
    $manifest = Join-Path $base 'SHA256SUMS'
    if ((Get-Item -LiteralPath $manifest -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Manifest reparse point refused' }
    if ((Hash-File $manifest) -ne $ManifestSha256.ToLowerInvariant()) { throw 'Bundle manifest hash mismatch' }
    $expected = @{}
    foreach ($line in Get-Content -LiteralPath $manifest) {
        if ($line -notmatch '^([a-fA-F0-9]{64})  ([A-Za-z0-9_.+@/-]+)$') { throw 'Invalid bundle manifest line' }
        $hash = $matches[1].ToLowerInvariant()
        $relative = $matches[2]
        if ($relative.StartsWith('/') -or ($relative.Split('/') -contains '..') -or ($relative.Split('/') -contains '.')) { throw 'Unsafe bundle manifest path' }
        if ($expected.ContainsKey($relative)) { throw 'Duplicate bundle manifest path' }
        $expected[$relative] = $hash
    }
    foreach ($required in @('setup-x86_64.exe','runtime-lock.json','repository/x86_64/setup.ini')) {
        if (-not $expected.ContainsKey($required)) { throw "Missing manifest entry: $required" }
    }
    $pending = New-Object Collections.Queue
    $pending.Enqueue($base)
    $seen = @{}
    while ($pending.Count -gt 0) {
        $directory = $pending.Dequeue()
        if ((Get-Item -LiteralPath $directory -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Bundle directory reparse point refused' }
        foreach ($item in Get-ChildItem -LiteralPath $directory -Force) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Bundle reparse point refused' }
            if ($item.PSIsContainer) { $pending.Enqueue($item.FullName); continue }
            $relative = $item.FullName.Substring($base.Length+1).Replace('\','/')
            if ($relative -eq 'SHA256SUMS') { continue }
            if (-not $expected.ContainsKey($relative) -or (Hash-File $item.FullName) -ne $expected[$relative]) { throw "Unverified bundle file: $relative" }
            $seen[$relative] = $true
        }
    }
    if ($seen.Count -ne $expected.Count) { throw 'Bundle manifest file set mismatch' }
    if ($SetupSha256 -notmatch '^[0-9a-fA-F]{64}$' -or $expected['setup-x86_64.exe'] -ne $SetupSha256.ToLowerInvariant()) { throw 'Setup SHA-256 mismatch' }
    Write-Host 'Exact bundle manifest and archive hashes PASS'
}
function Invoke-Setup([bool]$Remove) {
    if (-not $Bundle -or $SetupSha256 -notmatch '^[0-9a-fA-F]{64}$') { throw 'Verified bundle and expected Setup SHA-256 required' }
    $setup = Join-Path $Bundle 'setup-x86_64.exe'
    $repo = Join-Path $Bundle 'repository'
    if ((Hash-File $setup) -ne $SetupSha256.ToLowerInvariant()) { throw 'Setup SHA-256 mismatch' }
    $arguments = @('--quiet-mode','--verbose','--local-install','--no-admin','--no-verify','--no-shortcuts','--no-desktop','--root',('"{0}"' -f $Root),'--local-package-dir',('"{0}"' -f $repo))
    if ([Environment]::OSVersion.Version.Major -eq 6 -and [Environment]::OSVersion.Version.Minor -eq 1) { $arguments += '--allow-unsupported-windows' }
    if ($Remove) { $arguments += @('--remove-packages','samba-win7') } else { $arguments += @('--packages','samba-win7') }
    $process = Start-Process -FilePath $setup -ArgumentList $arguments -Wait -PassThru
    if ($process.ExitCode -ne 0) { throw "Native Setup failed: $($process.ExitCode)" }
}
switch ($Action) {
    'Install' {
        if (Test-Path -LiteralPath $Root) { throw 'Refusing existing root; upgrade is not implemented' }
        Assert-Bundle
        New-Item -ItemType Directory -Path $Root | Out-Null
        Set-ProtectedDirectory $Root -ReadUsers
        Invoke-Setup $false
        foreach ($name in @('smbd.exe','testparm.exe','smbpasswd.exe','smbcontrol.exe','cygrunsrv.exe')) {
            if (-not (Test-Path -LiteralPath (Join-Path $Root ('bin\'+$name)))) { throw "Missing $name" }
        }
        New-Item -ItemType Directory -Path $work | Out-Null
        Set-ProtectedDirectory $work
        foreach ($name in @('map.sh','service.sh')) {
            $body = [IO.File]::ReadAllText((Join-Path $scriptDir $name)).Replace("`r`n","`n")
            [IO.File]::WriteAllText((Join-Path $work $name),$body,(New-Object Text.UTF8Encoding($false)))
        }
        [IO.File]::WriteAllText((Join-Path $work 'port'),[string]$ResearchPort+[char]10,(New-Object Text.UTF8Encoding($false)))
        Assert-Root
        Write-Host 'Install PASS; no account or service registered'
    }
    'Configure' {
        Assert-Root
        if (Get-Service -Name $serviceName -ErrorAction SilentlyContinue) { throw 'Service name already in use' }
        if ((Find-Account 'smbshare') -or (Find-Account 'smbguest')) { throw 'Existing account collision; no changes performed' }
        $share = Join-Path $Root 'smb'
        if ((Get-Item -LiteralPath $share -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Reparse-point share refused' }
        if (@(Get-ChildItem -LiteralPath $share -Force).Count -ne 0) { throw 'Refusing ACL/owner changes on existing data' }
        $shareSids = @(New-Account 'smbshare' $false)
        $guestSids = @(New-Account 'smbguest' $true)
        if ($shareSids.Count -ne 1 -or $guestSids.Count -ne 1 -or $shareSids[0] -eq $guestSids[0]) { throw 'Account creation returned unexpected identity data' }
        $shareSid = [string]$shareSids[0]
        $guestSid = [string]$guestSids[0]
        Set-ProtectedDirectory $share -ShareSid $shareSid -GuestSid $guestSid
        Set-ProtectedDirectory (Join-Path $Root 'var\lib\samba\private')
        [IO.File]::WriteAllLines((Join-Path $work 'identity.txt'),[string[]]@($shareSid,$guestSid))
        Invoke-Checked $svc @('-I',$serviceName,'-p','/bin/bash','-a','--noprofile --norc /etc/samba/manager/service.sh','-t','manual','-1','/var/log/samba/scm.stdout','-2','/var/log/samba/scm.stderr')
        Assert-Service
        try { Invoke-Checked $svc @('-S',$serviceName); Wait-Marker 'mapping-ready' } finally { Stop-Samba }
        Set-SambaPassword
        Write-Host 'Configure PASS; manual service is stopped'
    }
    'Start' {
        Assert-Root; Assert-Service
        $port = [int](Get-Content -LiteralPath (Join-Path $work 'port'))
        if ((Get-Service -Name $serviceName).Status -eq 'Running') { throw 'Service already running' }
        if (@([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object {$_.Port -eq $port}).Count -gt 0) { throw "TCP $port in use; native SMB/firewall untouched" }
        Invoke-Checked $svc @('-S',$serviceName)
        $deadline = [DateTime]::UtcNow.AddSeconds(45)
        while ([DateTime]::UtcNow -lt $deadline) {
            if ((Get-Service -Name $serviceName).Status -eq 'Stopped') { throw 'Samba service stopped before listening' }
            if (@([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object {$_.Port -eq $port}).Count -gt 0) { Write-Host 'Start PASS'; exit 0 }
            Start-Sleep -Seconds 1
        }
        Stop-Samba
        throw 'Listener not ready'
    }
    'Stop' { Assert-Root; Stop-Samba; Write-Host 'Stop PASS' }
    'Password' { Assert-Root; Assert-Service; Set-SambaPassword }
    'Uninstall' {
        Assert-Root; Assert-Service; Assert-Bundle
        Stop-Samba
        Invoke-Checked $svc @('-R',$serviceName)
        Invoke-Setup $true
        if (Get-Service -Name $serviceName -ErrorAction SilentlyContinue) { throw 'Service still registered' }
        Write-Host 'Uninstall requested through native Setup; root, data and identities retained'
    }
}
