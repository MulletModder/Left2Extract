#!/usr/bin/env python3
"""Left2Extract online relay: lets 3DS consoles behind home routers play together.

Run it on any computer or small server that the internet can reach on one UDP port:

    python3 relay.py            (port 24873)
    python3 relay.py 5000       (another port)

Then type that computer's address in the game: CO-OP > WI-FI / ONLINE > ONLINE SERVER,
for example  play.example.com:24873  or  203.0.113.7:24873
It keeps nothing on disk and only passes packets between players in the same room.
"""
import random, socket, sys, time

ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"      # no I, O, 0, 1
MAX_ROOMS, ROOMS_PER_IP, MAX_GUESTS = 500, 8, 6
ROOM_IDLE, GUEST_IDLE = 40, 40                     # seconds
RATE, BURST = 300, 600                             # packets a second from one address
MAGIC = b"L2R1"


class Room:
    def __init__(self, code, host, token):
        self.code, self.host, self.token = code, host, token
        self.guests = {}                           # peer id -> [address, token, last seen]
        self.seen = time.monotonic()


class Relay:
    def __init__(self, port):
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.sock.bind(("", port))
        self.sock.settimeout(5)
        self.rooms, self.who, self.budget = {}, {}, {}   # who: address -> (room, peer id)

    def send(self, addr, data):
        try:
            self.sock.sendto(MAGIC + data, addr)
        except OSError:
            pass

    def allowed(self, addr, now):
        tokens, last = self.budget.get(addr, (BURST, now))
        tokens = min(BURST, tokens + (now - last) * RATE)
        self.budget[addr] = (tokens - 1 if tokens >= 1 else tokens, now)
        return tokens >= 1

    def close(self, room):
        self.rooms.pop(room.code, None)
        for a in [room.host] + [g[0] for g in room.guests.values()]:
            if self.who.get(a, (None,))[0] is room:
                del self.who[a]

    def leave(self, addr):
        room, peer = self.who.pop(addr, (None, 0))
        if room and peer == 1:
            self.close(room)
        elif room:
            room.guests.pop(peer, None)

    def host(self, addr, token):
        room, peer = self.who.get(addr, (None, 0))
        if not (room and peer == 1 and room.token == token):
            self.leave(addr)
            mine = sum(1 for r in self.rooms.values() if r.host[0] == addr[0])
            if len(self.rooms) >= MAX_ROOMS or mine >= ROOMS_PER_IP:
                return
            code = "".join(random.choices(ALPHABET, k=4))
            while code in self.rooms:
                code = "".join(random.choices(ALPHABET, k=4))
            room = self.rooms[code] = Room(code, addr, token)
            self.who[addr] = (room, 1)
            print(time.strftime("%H:%M:%S"), "room", code, "opened,", len(self.rooms), "open", flush=True)
        room.seen = time.monotonic()
        self.send(addr, b"h" + room.code.encode())

    def join(self, addr, code, token):
        room = self.rooms.get(code.decode("ascii", "replace"))
        if not room:
            self.send(addr, b"e\x01")
            return
        now = time.monotonic()
        for peer, g in room.guests.items():
            if g[1] == token:                      # same console, maybe behind a new port
                if g[0] != addr:
                    self.who.pop(g[0], None)
                    g[0] = addr
                    self.who[addr] = (room, peer)
                g[2] = now
                self.send(addr, b"j" + bytes([peer]))
                return
        self.leave(addr)
        free = [p for p in range(2, 2 + MAX_GUESTS) if p not in room.guests]
        if not free:
            self.send(addr, b"e\x02")
            return
        room.guests[free[0]] = [addr, token, now]
        self.who[addr] = (room, free[0])
        self.send(addr, b"j" + bytes([free[0]]))

    def handle(self, d, addr):
        now = time.monotonic()
        if len(d) < 5 or d[:4] != MAGIC or not self.allowed(addr, now):
            return
        cmd, body = d[4:5], d[5:]
        if cmd == b"D" and 2 <= len(body) <= 1401:
            room, peer = self.who.get(addr, (None, 0))
            if not room:
                return
            if peer == 1:
                room.seen = now
                g = room.guests.get(body[0])
                if g:
                    self.send(g[0], b"D\x01" + body[1:])
            else:
                room.guests[peer][2] = now
                self.send(room.host, b"D" + bytes([peer]) + body[1:])
        elif cmd == b"H" and len(body) == 8:
            self.host(addr, body)
        elif cmd == b"J" and len(body) == 12:
            self.join(addr, body[:4], body[4:])
        elif cmd == b"Q":
            self.leave(addr)

    def tidy(self):
        now = time.monotonic()
        for room in list(self.rooms.values()):
            if now - room.seen > ROOM_IDLE:
                self.close(room)
                continue
            for peer, g in list(room.guests.items()):
                if now - g[2] > GUEST_IDLE:
                    del room.guests[peer]
                    self.who.pop(g[0], None)
        for a in [a for a, (_, t) in self.budget.items() if now - t > 60]:
            del self.budget[a]

    def run(self):
        last = time.monotonic()
        while True:
            try:
                self.handle(*self.sock.recvfrom(2048))
            except (socket.timeout, ConnectionResetError):
                pass
            if time.monotonic() - last > 5:
                last = time.monotonic()
                self.tidy()


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 24873
    print("Left2Extract relay on UDP port", port, flush=True)
    try:
        Relay(port).run()
    except KeyboardInterrupt:
        pass
