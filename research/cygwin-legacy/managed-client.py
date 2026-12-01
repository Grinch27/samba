import os
import sys
import uuid
from pathlib import Path

from smbprotocol.connection import Connection, Dialects
from smbprotocol.exceptions import SMBAuthenticationError, SMBConnectionClosed, SMBResponseException
from impacket.smbconnection import SMBConnection, SessionError
from smbprotocol.file_info import FileRenameInformation
from smbprotocol.open import (
    SMB2SetInfoRequest,
    CreateDisposition, CreateOptions, FileAttributes, FilePipePrinterAccessMask,
    ImpersonationLevel, Open, ShareAccess,
)
from smbprotocol.session import Session
from smbprotocol.tree import TreeConnect


PORT = int(os.environ.get('SAMBA_TEST_PORT', '1445'))


def verify(host, dialect, password, share_dir):
    connection = Connection(uuid.uuid4(), host, PORT, require_signing=True)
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
            FilePipePrinterAccessMask.GENERIC_READ | FilePipePrinterAccessMask.GENERIC_WRITE | FilePipePrinterAccessMask.DELETE,
            FileAttributes.FILE_ATTRIBUTE_NORMAL,
            ShareAccess.FILE_SHARE_READ | ShareAccess.FILE_SHARE_WRITE,
            CreateDisposition.FILE_CREATE,
            CreateOptions.FILE_NON_DIRECTORY_FILE,
        )
        try:
            handle.write(contents, 0)
            new_name = "renamed-" + name
            rename = FileRenameInformation()
            rename["replace_if_exists"] = False
            rename["file_name"] = new_name
            request = SMB2SetInfoRequest()
            request["info_type"] = rename.INFO_TYPE
            request["file_info_class"] = rename.INFO_CLASS
            request["file_id"] = handle.file_id
            request["buffer"] = rename
            connection.receive(connection.send(request, sid=session.session_id,
                                               tid=tree.tree_connect_id))
            if (share_dir / name).exists():
                raise RuntimeError("SMB rename left original path")
            name = new_name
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
        print(f"{host} dialect=0x{dialect:04x} signed create/write/rename/read/delete PASS", flush=True)
    finally:
        connection.disconnect(True)


def reject_password(username, password, label):
    connection = Connection(uuid.uuid4(), "127.0.0.1", PORT, require_signing=True)
    connection.connect(dialect=Dialects.SMB_3_1_1, timeout=5)
    try:
        try:
            Session(connection, username, password, require_encryption=False,
                    auth_protocol="ntlm").connect()
        except SMBAuthenticationError:
            pass
        except SMBResponseException as exc:
            if exc.status not in (0xC000006D, 0xC000006A, 0xC0000022):
                raise
        else:
            raise RuntimeError("Invalid password was accepted")
        print(label + " rejection PASS", flush=True)
    finally:
        connection.disconnect(True)


def reject_anonymous(host):
    # Impacket explicitly sends anonymous NTLM authentication for empty credentials.
    # Require an actual server status rather than treating client errors as success.
    connection = SMBConnection(host, host, sess_port=PORT, timeout=10,
                               preferredDialect=0x0210)
    try:
        try:
            connection.login("", "")
            connection.connectTree("smb")
        except SessionError as exc:
            if exc.getErrorCode() not in (0xC0000022, 0xC000006D, 0xC000006E, 0xC0000072):
                raise
            print(f"{host} anonymous share rejection PASS: 0x{exc.getErrorCode():08x}", flush=True)
        else:
            raise RuntimeError("Anonymous share access accepted")
    finally:
        connection.close()


def reject_host(host, password):
    connection = Connection(uuid.uuid4(), host, PORT, require_signing=True)
    try:
        try:
            connection.connect(dialect=Dialects.SMB_3_1_1, timeout=5)
            session = Session(connection, "root", password, require_encryption=False,
                              auth_protocol="ntlm")
            session.connect()
            TreeConnect(session, "\\\\" + host + "\\smb").connect()
        except SMBResponseException as exc:
            if exc.status not in (0xC0000022, 0xC000006D, 0xC00000CC, 0xC00000D0):
                raise
        except (SMBConnectionClosed, OSError):
            # CI must also match the fresh server-side "Denied connection" log.
            pass
        else:
            raise RuntimeError(f"Non-whitelisted host {host} reached the share")
        print(f"{host} whitelist negative client probe PASS", flush=True)
    finally:
        if connection.transport is not None:
            connection.disconnect(True)


def main():
    password = Path(sys.argv[1]).read_text(encoding="utf-8").strip()
    share_dir = Path(sys.argv[2])
    if os.environ.get("SAMBA_TEST_ALLOW_ONLY"):
        allowed = os.environ["SAMBA_TEST_ALLOW_ONLY"]
        rejected = "::1" if allowed == "127.0.0.1" else "127.0.0.1"
        verify(allowed, Dialects.SMB_3_1_1, password, share_dir)
        reject_host(rejected, password)
        return
    for host in ("127.0.0.1", "::1"):
        reject_anonymous(host)
        for dialect in (Dialects.SMB_2_1_0, Dialects.SMB_3_1_1):
            verify(host, dialect, password, share_dir)
    reject_password("root", password + "-incorrect", "Wrong password")
    reject_password("smbguest", password, "Unprivileged guest account")
    reject_password("no-such-samba-user", password, "Unknown account")
    if len(sys.argv) > 3:
        old_password = Path(sys.argv[3]).read_text(encoding="utf-8").strip()
        reject_password("root", old_password, "Previous password")


if __name__ == "__main__":
    main()
