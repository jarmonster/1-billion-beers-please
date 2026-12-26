#!/usr/bin/env python3
"""A slow line for co-op tests: a UDP relay on 127.0.0.1 between the clients and the host.

  tasks/coop/slow_net.py --listen 24701 --host 24700 [--delay ms (one way)] [--jitter ms] [--loss %]
  host: ... -- --host=2 --port=24700      clients: ... -- --join=127.0.0.1 --port=24701

Prints KB/s and packets/s per client and direction every 5 s ("up" = client to host) and the totals at the end (SIGTERM,
Ctrl-C or --secs). Counted is what is sent into the line (lost packets included), UDP payload only; add 28 B per packet for IP + UDP.
--ctl FILE: write a number of seconds into FILE and the line is dead for that long (nothing gets through, both ways).
"""
import argparse, heapq, os, random, select, signal, socket, sys, time

ap = argparse.ArgumentParser()
ap.add_argument("--listen", type=int, required=True)
ap.add_argument("--host", type=int, default=24642)
ap.add_argument("--delay", type=float, default=0.0)
ap.add_argument("--jitter", type=float, default=0.0)
ap.add_argument("--loss", type=float, default=0.0)
ap.add_argument("--secs", type=float, default=0.0)
ap.add_argument("--every", type=float, default=5.0)
ap.add_argument("--ctl", default="")
a = ap.parse_args()

front = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
front.bind(("127.0.0.1", a.listen))
clients = {}   # client address -> {"n", "s": socket to the host, "up": [bytes, packets, all bytes, all packets], "down": ..., "t0", "t1"}
socks = {front: None}
queue = []     # (due, order, socket, data, address)
order = 0
dead_until = 0.0
running = True

def stop(*_):
    global running
    running = False

signal.signal(signal.SIGTERM, stop)
signal.signal(signal.SIGINT, stop)

def send(c, way, data, sock, to):
    global order
    now = time.monotonic()
    k = c[way]
    k[0] += len(data); k[1] += 1; k[2] += len(data); k[3] += 1
    c["t1"] = now
    if now < dead_until or random.random() * 100.0 < a.loss:
        return
    order += 1
    wait = max(0.0, a.delay + random.uniform(-a.jitter, a.jitter)) / 1000.0
    heapq.heappush(queue, (now + wait, order, sock, data, to))

def report(c, way, secs, i):
    b, p = c[way][i], c[way][i + 1]
    return "%s %.1f KB/s %.0f pkt/s" % (way, b / 1024.0 / secs, p / secs)

start = last = time.monotonic()
print("slow_net 127.0.0.1:%d -> %d delay=%g jitter=%g loss=%g" % (a.listen, a.host, a.delay, a.jitter, a.loss), flush=True)
while running:
    now = time.monotonic()
    if a.secs and now - start >= a.secs:
        break
    while queue and queue[0][0] <= now:
        _, _, sock, data, to = heapq.heappop(queue)
        try:
            sock.sendto(data, to)
        except OSError:
            pass
    wait = min(0.05, max(0.0, queue[0][0] - now)) if queue else 0.05
    for s in select.select(list(socks), [], [], wait)[0]:
        try:
            data, addr = s.recvfrom(65535)
        except OSError:
            continue
        if s is front:
            if addr not in clients:
                up = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
                up.bind(("127.0.0.1", 0))
                clients[addr] = {"n": len(clients) + 1, "s": up, "up": [0, 0, 0, 0], "down": [0, 0, 0, 0], "t0": time.monotonic(), "t1": 0.0}
                socks[up] = addr
            send(clients[addr], "up", data, clients[addr]["s"], ("127.0.0.1", a.host))
        else:
            send(clients[socks[s]], "down", data, front, socks[s])
    if a.ctl and os.path.exists(a.ctl):
        try:
            secs = float(open(a.ctl).read().strip())
            os.remove(a.ctl)
            dead_until = time.monotonic() + secs
            print("slow_net dead for %g s" % secs, flush=True)
        except (ValueError, OSError):
            pass
    now = time.monotonic()
    if now - last >= a.every:
        for c in clients.values():
            if c["up"][1] or c["down"][1]:
                print("slow_net t=%.0f client %d: %s | %s" % (now - start, c["n"], report(c, "up", now - last, 0), report(c, "down", now - last, 0)), flush=True)
            c["up"][0:2] = [0, 0]
            c["down"][0:2] = [0, 0]
        last = now
for c in clients.values():
    secs = max(c["t1"] - c["t0"], 0.001)
    print("slow_net TOTAL client %d over %.0f s: %s | %s" % (c["n"], secs, report(c, "up", secs, 2), report(c, "down", secs, 2)), flush=True)
