# Windows 7 managed deployment candidate

Not yet a release package. Verify the outer ZIP against published SHA256SUMS before running it.

Double-click deploy.cmd at the extracted bundle root. The launcher requests elevation and uses a process-local PowerShell execution policy only. Choose the install root (default C:\Samba), confirm local accounts and manual service creation, and set a Samba password. It installs, configures, and starts the service. If TCP 445 is occupied, it stops before installation, without changing Windows SMB services, drivers or firewall.

The default network configuration is loopback only. LAN interface configuration and real Win7 validation remain open; do not assume remote access. Login root maps to the nonprivileged smbshare account.

Individual commands remain in management/. Use the same -Root for customized installation. Install/uninstall require -Bundle, -SetupSha256 and -ManifestSha256. Password leaves the service stopped. Uninstall removes the service and native Samba package, preserving share, configuration, passdb and account SIDs. Existing roots, upgrade and recovery from partial Configure remain unimplemented.
