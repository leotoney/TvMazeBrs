"""Package this Roku channel, sideload it and capture the BrightScript console.

Standard library only (Python 3.8+). Device details come from environment
variables, never from .vscode/launch.json:
    ROKU_DEV_TARGET    the Roku's IP address
    ROKU_DEV_PASSWORD  the developer-mode (rokudev) password

Exit codes: 0 ok, 1 install failed or errors in the log, 2 not configured.

    python .claude/skills/roku-sideload/sideload.py [--log-seconds 20]
        [--deep-link "contentId=1&mediaType=movie"] [--zip-only] [--no-log]
"""
import argparse
import hashlib
import os
import re
import socket
import sys
import time
import urllib.error
import urllib.request
import uuid
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
DIST = ROOT / "dist"
ZIP_PATH = DIST / "channel.zip"
LOG_PATH = DIST / "last-log.txt"
CHANNEL_ITEMS = ["manifest", "source", "components", "images"]
ERROR_PATTERN = re.compile(
    r"compil\w* error|ERROR compiling|Syntax Error|Runtime Error|Brightscript Debugger>"
    r"|BrightScript Micro Debugger|STOP \(runtime error|crash",
    re.IGNORECASE,
)


def build_zip() -> int:
    """Zip the channel with manifest at the root and '/' separators."""
    DIST.mkdir(exist_ok=True)
    count = 0
    with zipfile.ZipFile(ZIP_PATH, "w", zipfile.ZIP_DEFLATED) as archive:
        for item in CHANNEL_ITEMS:
            path = ROOT / item
            if not path.exists():
                sys.exit(f"Missing '{item}' in {ROOT}")
            files = [path] if path.is_file() else sorted(p for p in path.rglob("*") if p.is_file())
            for f in files:
                archive.write(f, f.relative_to(ROOT).as_posix())
                count += 1
    print(f"Packaged {count} files -> {ZIP_PATH} ({ZIP_PATH.stat().st_size / 1024:,.0f} KB)")
    return count


def open_console(host: str):
    """Connect to port 8085 before installing, so compile output is captured.
    Only one client can hold it: a VS Code debug session or telnet blocks it."""
    try:
        sock = socket.create_connection((host, 8085), timeout=5)
        sock.setblocking(False)
        return sock
    except OSError as err:
        print(f"WARNING: couldn't open the console on {host}:8085 ({err}); "
              "is a debugger or telnet already attached? Continuing without the log.")
        return None


def upload(host: str, password: str) -> str:
    """POST the zip to the Development Application Installer (digest auth)."""
    boundary = uuid.uuid4().hex
    parts = [
        f'--{boundary}\r\nContent-Disposition: form-data; name="mysubmit"\r\n\r\nInstall\r\n'.encode(),
        (f'--{boundary}\r\nContent-Disposition: form-data; name="archive"; filename="channel.zip"\r\n'
         "Content-Type: application/zip\r\n\r\n").encode(),
        ZIP_PATH.read_bytes(),
        f"\r\n--{boundary}--\r\n".encode(),
    ]
    url = f"http://{host}/plugin_install"
    try:
        # urllib's digest handler sends the whole zip unauthenticated first;
        # the Roku answers 401 and resets the connection mid-upload. So fetch
        # the challenge with a bodyless request, then upload once, signed.
        challenge = digest_challenge(url)
        if challenge is None:
            return "HTTP 000 no digest challenge from the installer"
        auth = digest_header(challenge, "rokudev", password, "POST", "/plugin_install")
        request = urllib.request.Request(
            url, data=b"".join(parts), method="POST",
            headers={"Content-Type": f"multipart/form-data; boundary={boundary}",
                     "Authorization": auth})
        with urllib.request.urlopen(request, timeout=120) as response:
            return response.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as err:
        return f"HTTP {err.code} {err.reason}"
    except OSError as err:
        return f"CONNECTION ERROR {err}"


def digest_challenge(url: str):
    """GET the installer without credentials and parse its 401 challenge."""
    try:
        urllib.request.urlopen(url, timeout=10).close()
        return None  # no auth required: unexpected for a Roku
    except urllib.error.HTTPError as err:
        header = err.headers.get("WWW-Authenticate", "")
        if err.code != 401 or not header.lower().startswith("digest"):
            raise
        return dict(re.findall(r'(\w+)="?([^",]*)"?', header[len("digest"):]))


def digest_header(ch: dict, user: str, password: str, method: str, uri: str) -> str:
    """RFC 2617 Digest Authorization header (MD5, qop=auth when offered)."""
    def md5(text: str) -> str:
        return hashlib.md5(text.encode()).hexdigest()

    ha1 = md5(f"{user}:{ch['realm']}:{password}")
    ha2 = md5(f"{method}:{uri}")
    fields = {"username": user, "realm": ch["realm"], "nonce": ch["nonce"], "uri": uri}
    if "auth" in ch.get("qop", "").split(","):
        nc, cnonce = "00000001", uuid.uuid4().hex[:16]
        fields["response"] = md5(f"{ha1}:{ch['nonce']}:{nc}:{cnonce}:auth:{ha2}")
        header = ", ".join(f'{k}="{v}"' for k, v in fields.items())
        header += f', qop=auth, nc={nc}, cnonce="{cnonce}"'
    else:
        fields["response"] = md5(f"{ha1}:{ch['nonce']}:{ha2}")
        header = ", ".join(f'{k}="{v}"' for k, v in fields.items())
    if "opaque" in ch:
        header += f', opaque="{ch["opaque"]}"'
    return "Digest " + header


def ecp_launch(host: str, query: str = "") -> None:
    url = f"http://{host}:8060/launch/dev" + (f"?{query}" if query else "")
    try:
        urllib.request.urlopen(urllib.request.Request(url, data=b"", method="POST"), timeout=10).close()
    except OSError as err:
        print(f"WARNING: launch request failed ({err})")


def read_console(sock, seconds: int) -> str:
    print(f"----- console ({seconds}s) -----")
    chunks = []
    deadline = time.time() + seconds
    while time.time() < deadline:
        try:
            data = sock.recv(8192)
            if not data:
                break  # device closed the connection
            text = data.decode("utf-8", "replace")
            chunks.append(text)
            sys.stdout.write(text)
            sys.stdout.flush()
        except BlockingIOError:
            time.sleep(0.1)
        except OSError:
            break
    sock.close()
    print("\n----- end of console -----")
    return "".join(chunks)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--log-seconds", type=int, default=20,
                        help="how long to read the console after install")
    parser.add_argument("--deep-link", default="", help='e.g. "contentId=1&mediaType=movie"')
    parser.add_argument("--zip-only", action="store_true", help="build dist/channel.zip and stop")
    parser.add_argument("--no-log", action="store_true", help="don't read the console")
    args = parser.parse_args()

    build_zip()
    if args.zip_only:
        return 0

    host = os.environ.get("ROKU_DEV_TARGET", "")
    password = os.environ.get("ROKU_DEV_PASSWORD", "")
    if not host or not password:
        print("NOT CONFIGURED: set ROKU_DEV_TARGET (device IP) and ROKU_DEV_PASSWORD (rokudev password).")
        return 2

    sock = None if args.no_log else open_console(host)

    html = upload(host, password)
    installed = False
    if "Install Success" in html:
        print("INSTALL: success")
        installed = True
    elif "Identical to previous version" in html:
        print("INSTALL: identical to the installed version; relaunching it")
        installed = True
        if not args.deep_link:
            ecp_launch(host)
    elif html.startswith("HTTP 401"):
        print("INSTALL: failed - wrong password (401)")
    elif html.startswith("CONNECTION ERROR"):
        print(f"INSTALL: failed - can't reach the Roku: {html}")
    else:
        match = re.search(r"Install Failure[^<\"']*", html)
        print(f"INSTALL: failed - {match.group(0)}" if match
              else f"INSTALL: unexpected response:\n{html[:400]}")

    if installed and args.deep_link:
        print(f"DEEP LINK: launch/dev?{args.deep_link}")
        ecp_launch(host, args.deep_link)

    log_has_errors = False
    if sock is not None:
        log = read_console(sock, args.log_seconds)
        LOG_PATH.write_text(log, encoding="utf-8")
        match = ERROR_PATTERN.search(log)
        if match:
            log_has_errors = True
            print(f"LOG: errors found (matched '{match.group(0)}'). Full log: dist/last-log.txt")
        else:
            print("LOG: no compile or runtime errors seen. Full log: dist/last-log.txt")

    return 0 if installed and not log_has_errors else 1


if __name__ == "__main__":
    sys.exit(main())
