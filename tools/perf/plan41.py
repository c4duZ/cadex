"""Plan 41's scenarios (the Cadex Web, docs/plans/41-cadex-web.md): the page
on with no phone costs nothing, and a phone looking at a terminal that floods
gets at most ten screens a second while the app stays in its budget.

The phone is a WebSocket client here, on this Mac's tailnet address: the
app listens only there (WhoIs lets this Mac's own user in). Without a tailnet
the scenario with the phone is skipped, said so in the output."""
import base64
import json
import os
import socket
import struct
import subprocess
import threading
import time

# Not the default 47102: the owner's own Cadex holds it when their Cadex Web is on, and the test
# phone then talked to the owner's app and resized one of their terminals (2026-12-15). The 28 ports
# from here are the test instance's.
PORT = 47302
SETTINGS = {"web": {"enabled": True, "port": PORT}}
CLI = ["/usr/local/bin/tailscale", "/opt/homebrew/bin/tailscale", "/Applications/Tailscale.app/Contents/MacOS/Tailscale"]


def tailnet_ip():
    for cli in CLI:
        if os.path.exists(cli):
            out = subprocess.run([cli, "ip", "-4"], capture_output=True, text=True, timeout=10).stdout.strip()
            if out.startswith("100."):
                return out.splitlines()[0]
    return None


class Phone:
    """A minimal WebSocket client, as the page: masked frames, text only."""

    def __init__(self, ip, timeout=30):
        deadline = time.time() + timeout
        while True:
            try:
                self.sock = socket.create_connection((ip, PORT), timeout=5)
                break
            except OSError:
                if time.time() > deadline:
                    raise RuntimeError("the Cadex Web did not answer on the tailnet")
                time.sleep(1)
        key = base64.b64encode(os.urandom(16)).decode()
        host = f"{ip}:{PORT}"
        self.sock.sendall((f"GET /ws HTTP/1.1\r\nHost: {host}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                           f"Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\nOrigin: http://{host}\r\n\r\n").encode())
        head = b""
        while b"\r\n\r\n" not in head:
            head += self.sock.recv(4096)
        if b" 101 " not in head.split(b"\r\n")[0]:
            raise RuntimeError("the Cadex Web refused the test phone")
        self.buffer = head.split(b"\r\n\r\n", 1)[1]

    def send(self, message):
        data = json.dumps(message).encode()
        mask = os.urandom(4)
        header = bytes([0x81]) + (bytes([0x80 | len(data)]) if len(data) < 126 else bytes([0x80 | 126]) + struct.pack(">H", len(data)))
        self.sock.sendall(header + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(data)))

    def _need(self, count):
        while len(self.buffer) < count:
            chunk = self.sock.recv(65536)
            if not chunk:
                raise RuntimeError("the Cadex Web closed the test phone")
            self.buffer += chunk

    def receive(self):
        self._need(2)
        length = self.buffer[1] & 0x7F
        start = 2
        if length == 126:
            self._need(4)
            length, start = struct.unpack(">H", self.buffer[2:4])[0], 4
        elif length == 127:
            self._need(10)
            length, start = struct.unpack(">Q", self.buffer[2:10])[0], 10
        self._need(start + length)
        payload, self.buffer = self.buffer[start:start + length], self.buffer[start + length:]
        try:
            return json.loads(payload)
        except ValueError:
            return {}

    def close(self):
        self.sock.close()


def closed_scenario(perf):
    """The Cadex Web on, no phone: no timer runs, the app weighs what it weighs idle."""
    app = perf.TestApp("idle", perf.ROOT, settings=SETTINGS)
    try:
        app.sample(16)
        tail = app.sample(10)
        mb, cpu = max(m for m, _ in tail), perf.avg([c for _, c in tail])
        print(f"    {mb:.0f} MB, {cpu:.1f} % CPU with the Cadex Web on and no phone")
        return {"web_closed_mb": mb, "web_closed_cpu": cpu}
    finally:
        app.close()


def open_scenario(perf):
    """A phone on a terminal that floods: screens per second, the app's memory and CPU."""
    ip = tailnet_ip()
    if not ip:
        print("    skipped: this Mac is not on a tailnet")
        return {}
    app = perf.TestApp("flood", perf.ROOT, seconds=40, settings=SETTINGS)
    phone = None
    try:
        app.sample(6)
        phone = Phone(ip)
        terminal = None
        deadline = time.time() + 20
        while terminal is None and time.time() < deadline:
            message = phone.receive()
            if message.get("type") == "home":
                found = [t for p in message.get("projects", []) for t in p.get("terminals", [])]
                if len(found) != 1:
                    # The test instance has one terminal; more is someone else's Cadex. Never view it.
                    raise RuntimeError(f"the test phone reached an app with {len(found)} terminals, not the test instance")
                terminal = found[0]["id"] if found else None
        if terminal is None:
            raise RuntimeError("the test phone saw no terminal")
        phone.send({"type": "view", "terminal": terminal, "cols": 44, "rows": 40})
        screens = []
        stop = threading.Event()

        def count():
            phone.sock.settimeout(1)
            while not stop.is_set():
                try:
                    if phone.receive().get("type") == "screen":
                        screens.append(time.time())
                except (socket.timeout, RuntimeError, OSError):
                    continue

        reader = threading.Thread(target=count, daemon=True)
        reader.start()
        app.sample(2)
        start = time.time()
        during = app.sample(20)
        seconds = time.time() - start
        stop.set()
        rate = len([t for t in screens if t >= start]) / seconds
        mb, cpu = max(m for m, _ in during), perf.avg([c for _, c in during])
        print(f"    {rate:.1f} screens/s to the phone; {mb:.0f} MB, {cpu:.1f} % CPU while `yes` floods")
        if rate < 5:
            # 0 screens/s passed the ceiling silently while the phone watched the wrong app (2026-12-15).
            raise RuntimeError(f"the phone got {rate:.1f} screens/s from a flooding terminal")
        return {"web_flood_screens_per_s": rate, "web_flood_peak_mb": mb, "web_flood_cpu": cpu}
    finally:
        if phone:
            phone.close()
        app.close()
