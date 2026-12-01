# 待确认：最小运行环境 smbd 子进程、真实 SMB2/3 及 IPv6 回环。
# 歧义：高端口回环研究不等于 TCP 445、Win7 实机或完整发布验收。
# 后续研究：重命名、匿名及非白名单拒绝、正式服务生命周期。
# 潜在优化：复用已验证原生 Setup Artifact，不重复编译。
# 风险：仅一次性 GitHub-hosted Windows Runner；不修改原生 SMB 服务及防火墙。
# 验证重点：真实 SYSTEM、受限账户、签名、两种 dialect、真实文件读写删除、清理。
param([Parameter(Mandatory=$true)][string]$Root,
      [Parameter(Mandatory=$true)][string]$Report,
      [Parameter(Mandatory=$true)][string]$Python)
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or $env:RUNNER_OS -ne 'Windows') {
    throw 'Only a disposable GitHub-hosted Windows runner is supported'
}
$rootPath = [IO.Path]::GetFullPath($Root)
$tempPath = [IO.Path]::GetFullPath($env:RUNNER_TEMP).TrimEnd('\') + '\'
if (-not $rootPath.StartsWith($tempPath, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Research root must be inside RUNNER_TEMP'
}
if (Get-LocalUser -Name smbshare -ErrorAction SilentlyContinue) {
    throw 'Refusing to alter an existing smbshare account'
}
if (Get-LocalUser -Name smbguest -ErrorAction SilentlyContinue) {
    throw 'Refusing to alter an existing smbguest account'
}
$task = "SambaProtocol-$([Guid]::NewGuid().ToString('N'))"
$work = Join-Path $env:RUNNER_TEMP $task
$created = $false
$guestCreated = $false
$registered = $false
New-Item -ItemType Directory -Path $work | Out-Null
# Limit task script and result access to SYSTEM and administrators.
& icacls.exe $work /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Cannot protect task directory' }
try {
    if (Get-NetTCPConnection -LocalPort 1445 -State Listen -ErrorAction SilentlyContinue) {
        throw 'Research TCP 1445 already in use'
    }
    $secret = ConvertTo-SecureString ("aA1!" + [Guid]::NewGuid().ToString('N')) -AsPlainText -Force
    $account = New-LocalUser -Name smbshare -Password $secret -Description 'Disposable Samba CI identity'
    $created = $true
    # An internal guest identity is mandatory even when guest access is disabled.
    # Keep a distinct non-privileged disabled Windows account without a Samba password.
    $guestSecret = ConvertTo-SecureString ('aA1!' + [Guid]::NewGuid().ToString('N')) -AsPlainText -Force
    $guest = New-LocalUser -Name smbguest -Password $guestSecret -Disabled -Description 'Disposable Samba internal guest identity'
    $guestCreated = $true
    $sid = $account.SID.Value
    $share = Join-Path $rootPath 'smb'
    & icacls.exe $share /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' ("*"+$sid+":(OI)(CI)M") | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Cannot set isolated share ACL' }
    & icacls.exe $share /deny ('*' + $guest.SID.Value + ':(OI)(CI)F') | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Cannot deny guest identity share access' }
    # Samba's mode-only ACL fallback must see the share account as owner.
    # Only change the newly installed, empty disposable share, never an existing tree.
    if (@(Get-ChildItem -LiteralPath $share -Force).Count -ne 0) {
        throw 'Refusing ownership changes on a nonempty research share'
    }
    & icacls.exe $share /setowner ('*' + $sid) | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Cannot set dedicated share owner' }
    $owner = (Get-Acl -LiteralPath $share).GetOwner([Security.Principal.SecurityIdentifier]).Value
    if ($owner -ne $sid) { throw 'Unexpected NTFS share owner SID' }
    Write-Host 'Native NTFS dedicated share owner PASS'
    Write-Host 'Native NTFS share ACL:'
    & icacls.exe $share
    if ($LASTEXITCODE -ne 0) { throw 'Cannot inspect isolated share ACL' }
    $private = Join-Path $rootPath 'var/lib/samba/private'
    & icacls.exe $private /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Cannot protect passdb directory' }
    $shell = @'
set -euo pipefail
export PATH=/usr/bin:/bin
# Native wrapper verifies SYSTEM before invoking this script.
system=$(getent passwd 18)
[[ $(id -u) == 18 && "$system" == *S-1-5-18* ]]
account=$(getent passwd smbshare)
[[ -n "$account" && "$account" != *S-1-5-18* ]]
printf 'Native SYSTEM uid=%s; share account uid=%s\n' "$(id -u)" "$(cut -d: -f3 <<< "$account")"
# A fresh process tree is required to read the new files/db mapping.
# Only the genuine SYSTEM SID is mapped to uid/gid 0 in this isolated root.
group=$(getent group 18)
[[ "$group" == *S-1-5-18* ]]
printf '%s\n' "$system" | awk -F: 'BEGIN {OFS=":"} {$1="root";$3=0;$4=0;print}' > /etc/passwd
printf '%s\n' "$account" >> /etc/passwd
guest=$(getent passwd smbguest)
[[ -n "$guest" && "$guest" != *S-1-5-18* ]]
printf '%s\n' "$guest" | awk -F: 'BEGIN {OFS=":"} {$1="nobody";print}' >> /etc/passwd
printf '%s\n' "$group" | awk -F: 'BEGIN {OFS=":"} {$1="root";$3=0;print}' > /etc/group
printf 'passwd: files db\ngroup: files db\n' > /etc/nsswitch.conf
'@
    $password = 'aA1!' + [Guid]::NewGuid().ToString('N') + [Guid]::NewGuid().ToString('N')
    [IO.File]::WriteAllText((Join-Path $work 'secret.txt'), $password + [string][char]10, [Text.UTF8Encoding]::new($false))
    Remove-Variable password
    $second = @'
set -euo pipefail
export PATH=/usr/bin:/bin
[[ $(id -u) == 0 && $(id -g) == 0 ]]
[[ $(getent passwd 0) == *S-1-5-18* ]]
entry=$(getent passwd smbshare)
uid=$(cut -d: -f3 <<< "$entry")
[[ "$uid" =~ ^[0-9]+$ && "$uid" != 0 && "$uid" != 18 ]]
guest_uid=$(getent passwd nobody | cut -d: -f3)
[[ "$guest_uid" =~ ^[0-9]+$ && "$guest_uid" != 0 && "$guest_uid" != 18 && "$guest_uid" != "$uid" ]]
printf 'Separate internal guest UID PASS\n'
[[ $(stat -c '%u' /smb) == "$uid" ]]
[[ $(stat -c '%a' /smb) =~ ^[0-7]*[2367][0-7][0-7]$ ]]
printf 'Dedicated POSIX share owner and owner-write mode PASS\n'
work=$(dirname "$0")
IFS= read -r secret < "$work/secret.txt"
printf '%s\n%s\n' "$secret" "$secret" | smbpasswd -L -s -a -c /etc/samba/smb.conf smbshare
unset secret
test -s /var/lib/samba/private/passdb.tdb
printf 'Minimal runtime SYSTEM mapping and passdb PASS\n'
# Compare ordinary directory enumeration against Cygwin's proc-fd view.
# These diagnostics never alter ACLs or bypass Samba access checks.
(
    cd /smb
    exec 9< .
    printf 'Directory path: '; pwd
    printf 'Share ownership and POSIX mode: '; stat -c '%a %u %g %F' .
    printf 'Account mapping: '; getent passwd smbshare
    printf 'Share ACL as seen by Cygwin:\n'
    if command -v getfacl >/dev/null 2>&1; then getfacl .; else printf 'getfacl unavailable\n'; fi
    printf 'Cygwin fd target: '; readlink /proc/self/fd/9 || true
    printf 'Direct directory enumeration: '
    if ls -A . >/dev/null; then printf 'PASS\n'; else printf 'FAIL\n'; fi
    printf 'Proc-fd directory enumeration: '
    if ls -A /proc/self/fd/9/ >/dev/null; then printf 'PASS\n'; else printf 'FAIL\n'; fi
    printf 'Proc-fd traversal: '
    if (cd /proc/self/fd/9/ && pwd >/dev/null); then printf 'PASS\n'; else printf 'FAIL\n'; fi
    exec 9<&-
)
# Cygwin exposes GUID interface names longer than Samba iface_struct.name[16].
# Explicit IP/netmask entries use Samba's existing manual-interface path.
# The listener addresses and hosts allow/deny remain exactly loopback-only.
# IPv6 uses a full mask because this Samba parser treats >2 characters as an address.
# Allow smbd to create its own session: killkids() signals its process group on exit.
smbd --daemon --foreground --debug-stdout -d '3 vfs:5 acls:5 auth:1 passdb:1' -s /etc/samba/smb.conf -p 1445 \
    --option='interfaces=127.0.0.1/30 ::1/ffff:ffff:ffff:ffff:ffff:ffff:ffff:fffc' \
    --option='case sensitive=yes' \
    > "$work/smbd.log" 2>&1 &
pid=$!
cleanup() {
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
}
trap cleanup EXIT
for attempt in $(seq 1 120); do
    if ! kill -0 "$pid" 2>/dev/null; then
        wait "$pid" || exit "$?"
        exit 1
    fi
    if [ -f "$work/stop" ]; then
        printf 'Research smbd stopped on request\n'
        exit 0
    fi
    sleep 1
done
exit 1
'@
    $client = @'
import sys
import uuid
from pathlib import Path

from smbprotocol.connection import Connection, Dialects
from smbprotocol.exceptions import SMBAuthenticationError, SMBResponseException
from smbprotocol.open import (
    CreateDisposition, CreateOptions, FileAttributes, FilePipePrinterAccessMask,
    ImpersonationLevel, Open, ShareAccess,
)
from smbprotocol.session import Session
from smbprotocol.tree import TreeConnect


def verify(host, dialect, password, share_dir):
    connection = Connection(uuid.uuid4(), host, 1445, require_signing=True)
    connection.connect(dialect=dialect, timeout=5)
    try:
        if connection.dialect != dialect:
            raise RuntimeError("Unexpected SMB dialect")
        if not connection.server_security_mode & 0x0002:
            raise RuntimeError("Server did not advertise mandatory SMB signing")
        session = Session(connection, "root", password, require_encryption=False,
                          auth_protocol="ntlm")
        session.connect()
        if not session.signing_required or not session.signing_key:
            raise RuntimeError("SMB signing not active")
        tree = TreeConnect(session, "\\\\" + host + "\\smb")
        tree.connect()
        print(f'{host} dialect=0x{dialect:04x} signed authentication and tree connect PASS', flush=True)
        name = "ci-probe-" + uuid.uuid4().hex + ".bin"
        contents = uuid.uuid4().bytes * 64
        handle = Open(tree, name)
        handle.create(
            ImpersonationLevel.Impersonation,
            FilePipePrinterAccessMask.GENERIC_READ | FilePipePrinterAccessMask.GENERIC_WRITE,
            FileAttributes.FILE_ATTRIBUTE_NORMAL,
            ShareAccess.FILE_SHARE_READ | ShareAccess.FILE_SHARE_WRITE,
            CreateDisposition.FILE_CREATE,
            CreateOptions.FILE_NON_DIRECTORY_FILE,
        )
        try:
            handle.write(contents, 0)
        finally:
            handle.close(False)
        if (share_dir / name).read_bytes() != contents:
            raise RuntimeError("SMB written bytes do not match NTFS")
        handle = Open(tree, name)
        handle.create(
            ImpersonationLevel.Impersonation,
            FilePipePrinterAccessMask.GENERIC_READ | FilePipePrinterAccessMask.DELETE,
            FileAttributes.FILE_ATTRIBUTE_NORMAL,
            0,
            CreateDisposition.FILE_OPEN,
            CreateOptions.FILE_NON_DIRECTORY_FILE | CreateOptions.FILE_DELETE_ON_CLOSE,
        )
        try:
            if handle.read(0, len(contents)) != contents:
                raise RuntimeError("SMB read mismatch")
        finally:
            handle.close(False)
        if (share_dir / name).exists():
            raise RuntimeError("SMB delete-on-close did not remove file")
        print(f"{host} dialect=0x{dialect:04x} signed read/write/delete PASS", flush=True)
    finally:
        connection.disconnect(True)


def reject_wrong_password(password):
    connection = Connection(uuid.uuid4(), "127.0.0.1", 1445, require_signing=True)
    connection.connect(dialect=Dialects.SMB_3_1_1, timeout=5)
    try:
        try:
            Session(connection, "root", password + "-incorrect", require_encryption=False,
                    auth_protocol="ntlm").connect()
        except SMBAuthenticationError:
            pass
        except SMBResponseException as exc:
            if exc.status not in (0xC000006D, 0xC000006A, 0xC0000022):
                raise
        else:
            raise RuntimeError("Invalid password was accepted")
        print("Wrong password rejection PASS", flush=True)
    finally:
        connection.disconnect(True)


def main():
    password = Path(sys.argv[1]).read_text(encoding="utf-8").strip()
    share_dir = Path(sys.argv[2])
    for host in ("127.0.0.1", "::1"):
        for dialect in (Dialects.SMB_2_1_0, Dialects.SMB_3_1_1):
            verify(host, dialect, password, share_dir)
    reject_wrong_password(password)


if __name__ == "__main__":
    main()
'@
    $clientPath = Join-Path $work 'client.py'
    [IO.File]::WriteAllText($clientPath, $client, [Text.UTF8Encoding]::new($false))
    $firstPath = Join-Path $work 'map.sh'
    $secondPath = Join-Path $work 'probe.sh'
    [IO.File]::WriteAllText($firstPath, ($shell -replace "`r`n", "`n"), [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText($secondPath, ($second -replace "`r`n", "`n"), [Text.UTF8Encoding]::new($false))
    $wrapper = @'
param($Root,$Work)
$ErrorActionPreference = 'Stop'
$rc = 1
try {
    if ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value -ne 'S-1-5-18') {
        throw 'Not the real SYSTEM token'
    }
    $bash = Join-Path $Root 'bin/bash.exe'
    $env:PATH = "$Root\bin;$env:SystemRoot\System32;$env:SystemRoot"
    foreach ($file in @('map.sh','probe.sh')) {
        $script = (Join-Path $Work $file).Replace('\','/')
        # Windows PowerShell 5.1 treats redirected native stderr as a
        # terminating NativeCommandError under ErrorActionPreference=Stop.
        # Capture both streams without changing the shell's exit status.
        $stdout = Join-Path $Work ($file + '.stdout')
        $stderr = Join-Path $Work ($file + '.stderr')
        $process = Start-Process -FilePath $bash -ArgumentList @('--noprofile', '--norc', ('"{0}"' -f $script)) -Wait -PassThru -NoNewWindow -RedirectStandardOutput $stdout -RedirectStandardError $stderr
        foreach ($stream in @($stdout, $stderr)) {
            Get-Content -LiteralPath $stream | Add-Content -LiteralPath (Join-Path $Work 'result.txt')
        }
        if ($process.ExitCode -ne 0) { throw "$file failed ($($process.ExitCode))" }
    }
    $rc = 0
} catch {
    $_ | Out-String | Add-Content (Join-Path $Work 'result.txt')
} finally {
    Set-Content -LiteralPath (Join-Path $Work 'exit.txt') -Value $rc
}
exit $rc
'@
    $wrapperPath = Join-Path $work 'run.ps1'
    Set-Content -LiteralPath $wrapperPath -Value $wrapper -Encoding utf8
    $action = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument ('-NoProfile -NonInteractive -File "{0}" -Root "{1}" -Work "{2}"' -f $wrapperPath,$rootPath,$work)
    $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    $settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Minutes 3)
    Register-ScheduledTask -TaskName $task -Action $action -Principal $principal -Settings $settings | Out-Null
    $registered = $true
    Start-ScheduledTask -TaskName $task
    $deadline = [DateTime]::UtcNow.AddSeconds(30)
    $exitFile = Join-Path $work 'exit.txt'
    $ready = $false
    try {
        while ([DateTime]::UtcNow -lt $deadline) {
            if (Test-Path -LiteralPath $exitFile) { throw 'SYSTEM protocol server exited before listening' }
            $listeners = @(Get-NetTCPConnection -LocalPort 1445 -State Listen -ErrorAction SilentlyContinue)
            if ($listeners | Where-Object { $_.LocalAddress -notin @('127.0.0.1', '::1') }) {
                throw 'Unexpected non-loopback listener'
            }
            if (($listeners.LocalAddress -contains '127.0.0.1') -and ($listeners.LocalAddress -contains '::1')) {
                $ready = $true
                break
            }
            Start-Sleep -Seconds 1
        }
        if (-not $ready) { throw 'IPv4 and IPv6 loopback listeners did not become ready' }
        & $Python $clientPath (Join-Path $work 'secret.txt') $share
        if ($LASTEXITCODE -ne 0) { throw "SMB client probe failed ($LASTEXITCODE)" }
    } finally {
        New-Item -ItemType File -Force (Join-Path $work 'stop') | Out-Null
        $deadline = [DateTime]::UtcNow.AddSeconds(15)
        while (-not (Test-Path -LiteralPath $exitFile) -and [DateTime]::UtcNow -lt $deadline) {
            Start-Sleep -Seconds 1
        }
        foreach ($name in @('result.txt', 'smbd.log')) {
            $log = Join-Path $work $name
            if (Test-Path -LiteralPath $log) {
                Get-Content -LiteralPath $log | Tee-Object -FilePath $Report -Append
            }
        }
    }
    if (-not (Test-Path -LiteralPath $exitFile)) { throw 'SYSTEM server did not stop in time' }
    if ((Get-Content -LiteralPath $exitFile -Raw).Trim() -ne '0') { throw 'SYSTEM protocol probe failed' }
} finally {
    if ($registered) {
        Stop-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue
        Unregister-ScheduledTask -TaskName $task -Confirm:$false
    }
    if ($guestCreated) { Remove-LocalUser -Name smbguest }
    if ($created) { Remove-LocalUser -Name smbshare }
    $secretFile = Join-Path $work 'secret.txt'
    if (Test-Path -LiteralPath $secretFile) { Remove-Item -LiteralPath $secretFile -Force }
}
