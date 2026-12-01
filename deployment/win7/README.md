# Windows 7 managed deployment candidate

Not yet a release package. Run from 64-bit Windows PowerShell as Administrator.
Use a new dedicated local NTFS root whose parent is administrator-controlled.
Install verifies the full offline repository manifest; Configure explicitly creates
the two local accounts and registers a manual LocalSystem service. Configure
prompts for the first Samba password and leaves the service stopped. The network
login remains root, mapped to smbshare, never the privileged SYSTEM UID.

The batch entry points delegate to manage.ps1. Install and uninstall require
-Bundle, -SetupSha256 and -ManifestSha256 from the verified release bundle.
Use the same -Root for each command if customized. Default C:\Samba.
Password leaves the service stopped; run start.cmd when ready.
Uninstall removes the service and native Samba package, preserving share,
configuration, password database and account SIDs. No recursive root deletion.
TCP 445 conflicts are fail-closed; no native SMB or firewall modifications.
Existing roots, upgrade and recovery from partial Configure remain unimplemented.
The service wrapper translates only the default loopback interfaces for Cygwin;
explicit LAN interface and whitelist acceptance is still required.
Win7 real-machine validation remains open.
