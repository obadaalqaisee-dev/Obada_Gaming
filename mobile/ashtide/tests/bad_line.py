"""A bad Wi-Fi between guests and the host: every packet is late by a different amount and some never arrive.
usage: python3 bad_line.py <listen port> <host port> <delay ms, one way> <jitter ms> <loss %>"""
import heapq, random, select, socket, sys, time
listen, to, delay, jitter, loss = int(sys.argv[1]), int(sys.argv[2]), *map(float, sys.argv[3:6])
front = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); front.bind(('0.0.0.0', listen)); back = {}; q = []; n = 0
while True:
    wait = max(0, q[0][0] - time.time()) if q else 1
    for s in select.select([front, *back.values()], [], [], min(wait, .002) if q else 1)[0]:
        d, a = s.recvfrom(4096)
        if s is front:
            if a not in back: back[a] = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); back[a].bind(('127.0.0.1', 0))
            out, dst = back[a], ('127.0.0.1', to)
        else: out, dst = front, next(k for k, v in back.items() if v is s)
        if random.random() * 100 >= loss: n += 1; heapq.heappush(q, (time.time() + max(0, random.gauss(delay, jitter)) / 1000, n, out, d, dst))
    while q and q[0][0] <= time.time(): _, _, out, d, dst = heapq.heappop(q); out.sendto(d, dst)
