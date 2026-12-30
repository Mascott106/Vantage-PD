# Draws the launch animation from the card art. No extra packages needed, just run:
#   python Art/launch_animation.py
# The timing and movement knobs are right below if you want to play with it.

import math
import os
import struct
import zlib

FRAMES = 24  # the launcher plays 20 of these a second
W, H = 400, 240
CARD_X, CARD_Y, CARD_W, CARD_H = 25, 43, 350, 155  # where the launcher draws the card
DIE_START = (190, 120, 54)  # x, y, radius of the die on the card
DIE_END = (200, 110, 50)  # where main.lua draws its dice
ROLL_START, ROLL_END = 2, 19
HOP = 38
LETTER_START, LETTER_STAGGER = 2, 0.7

ASSETS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Source", "SystemAssets")
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


def save(path, pixels):
    # 0 is black, 1 is white, None is see-through
    raw = b""
    for row in pixels:
        raw += b"\0" + b"".join(b"\0\0" if p is None else (b"\xff\xff" if p else b"\0\xff") for p in row)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", len(pixels[0]), len(pixels), 8, 4, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        f.write(chunk(b"IEND", b""))


def load_card():
    # Only reads the 1-bit card.png we already have
    with open(os.path.join(ASSETS, "card.png"), "rb") as f:
        data = f.read()
    w, h, depth, color = struct.unpack(">IIBB", data[16:26])
    if (w, h, depth, color) != (CARD_W, CARD_H, 1, 0):
        raise SystemExit("card.png needs to be a 350x155 1-bit grayscale PNG")
    pos, idat = 8, b""
    while pos < len(data):
        size, kind = struct.unpack(">I4s", data[pos:pos + 8])
        if kind == b"IDAT":
            idat += data[pos + 8:pos + 8 + size]
        pos += 12 + size
    raw, stride = zlib.decompress(idat), (w + 7) // 8 + 1
    if any(raw[y * stride] for y in range(h)):
        raise SystemExit("card.png uses PNG filters this script doesn't read")
    return [[(raw[y * stride + 1 + x // 8] >> (7 - x % 8)) & 1 for x in range(w)] for y in range(h)]


def find_letters(card):
    # Letters are the big connected blobs, the die is all loose dots
    seen, letters = set(), []
    for y in range(CARD_H):
        for x in range(CARD_W):
            if card[y][x] or (x, y) in seen:
                continue
            blob, todo = [], [(x, y)]
            seen.add((x, y))
            while todo:
                cx, cy = todo.pop()
                blob.append((cx + CARD_X, cy + CARD_Y))
                for n in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if 0 <= n[0] < CARD_W and 0 <= n[1] < CARD_H and not card[n[1]][n[0]] and n not in seen:
                        seen.add(n)
                        todo.append(n)
            if len(blob) > 20:
                letters.append(blob)
    return sorted(letters, key=lambda b: min(p[0] for p in b))


def dot(a, b):
    return sum(i * j for i, j in zip(a, b))


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def unit(a):
    n = math.sqrt(dot(a, a))
    return tuple(i / n for i in a)


def make_d20():
    g = (1 + math.sqrt(5)) / 2
    points = []
    for a in (-1, 1):
        for b in (-g, g):
            points += [(0, a, b), (a, b, 0), (b, 0, a)]
    faces = [
        (i, j, k)
        for i in range(12) for j in range(i + 1, 12) for k in range(j + 1, 12)
        if all(abs(math.dist(points[p], points[q]) - 2) < 1e-6 for p, q in ((i, j), (j, k), (i, k)))
    ]
    # Turn it so one face looks straight at us, pointing down like the card art
    middle = tuple(sum(points[i][n] for i in faces[0]) / 3 for n in range(3))
    z = unit(middle)
    down = unit(tuple(p - m for p, m in zip(points[faces[0][0]], middle)))
    x = cross(down, z)
    points = [(dot(p, x), dot(p, down), dot(p, z)) for p in points]
    size = max(math.hypot(p[0], p[1]) for p in points)
    return [tuple(c / size for c in p) for p in points], faces


def spin(p, axis, angle):
    c, s = math.cos(angle), math.sin(angle)
    k, d = cross(axis, p), dot(axis, p)
    return tuple(p[i] * c + k[i] * s + axis[i] * d * (1 - c) for i in range(3))


def line_distance(px, py, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    t = max(0, min(1, ((px - a[0]) * dx + (py - a[1]) * dy) / (dx * dx + dy * dy or 1)))
    return math.hypot(px - a[0] - t * dx, py - a[1] - t * dy)


def clamp(v):
    return max(0, min(1, v))


def smooth(v):
    v = clamp(v)
    return v * v * (3 - 2 * v)


def draw_die(pixels, points, faces, frame):
    u = clamp((frame - ROLL_START) / (ROLL_END - ROLL_START))
    e = smooth(u)
    cx, cy, r = (a + (b - a) * e for a, b in zip(DIE_START, DIE_END))
    cy -= HOP * math.sin(math.pi * u)
    if frame > ROLL_END:  # little bounce on landing
        cy -= 5 * math.sin(math.pi * clamp((frame - ROLL_END) / (FRAMES - 2 - ROLL_END)))
    turned = [spin(p, unit((0.75, 0.6, 0.25)), 2 * math.pi * (1 - e)) for p in points]
    flat = [(cx + p[0] * r, cy + p[1] * r) for p in turned]
    light = unit((-0.5, -0.7, 0.8))
    shine = smooth((frame - 1) / 4)
    fade = 1 - smooth((frame - 14) / 6)

    edges, front = {}, []
    for f in faces:
        a, b, c = (turned[i] for i in f)
        n = unit(tuple(sum(v) for v in zip(a, b, c)))
        if n[2] <= 1e-6:
            continue
        shade = (0.25 * (1 - shine) + 0.6 * (1 - max(0, dot(n, light))) * shine) * fade
        front.append(([flat[i] for i in f], shade))
        for i, j in ((f[0], f[1]), (f[1], f[2]), (f[0], f[2])):
            edges[(i, j)] = edges.get((i, j), 0) + 1
    # An edge with only one face showing is part of the outline
    lines = [(flat[i], flat[j], 1.0 if count == 1 else 0.6) for (i, j), count in edges.items()]

    for y in range(max(0, int(cy - r - 3)), min(H, int(cy + r + 4))):
        for x in range(max(0, int(cx - r - 3)), min(W, int(cx + r + 4))):
            px, py = x + 0.5, y + 0.5
            if any(line_distance(px, py, a, b) <= t for a, b, t in lines):
                pixels[y][x] = 0
                continue
            for (a, b, c), shade in front:
                sides = [(q[0] - p[0]) * (py - p[1]) - (q[1] - p[1]) * (px - p[0]) for p, q in ((a, b), (b, c), (c, a))]
                if min(sides) >= 0 or max(sides) <= 0:
                    pixels[y][x] = 0 if (BAYER[(y + 3) % 4][(x + 3) % 4] + 0.5) / 16 < shade else 1
                    break


def draw_letters(pixels, letters, frame):
    ink, gap = set(), set()
    for i, blob in enumerate(letters):
        t = max(0, frame - LETTER_START - i * LETTER_STAGGER)
        drop = round(-6 * t + 4.4 * t * t)  # a small jump, then gravity wins
        for x, y in blob:
            if y + drop < H:
                ink.add((x, y + drop))
    for x, y in ink:
        for dx in range(-2, 3):
            for dy in range(-2, 3):
                if dx * dx + dy * dy <= 5 and 0 <= x + dx < W and 0 <= y + dy < H:
                    gap.add((x + dx, y + dy))
    for x, y in gap:
        pixels[y][x] = 1
    for x, y in ink:
        if y >= 0:
            pixels[y][x] = 0


def main():
    card = load_card()
    letters = find_letters(card)
    points, faces = make_d20()
    folder = os.path.join(ASSETS, "launchImages")
    os.makedirs(folder, exist_ok=True)
    for name in os.listdir(folder):
        if name.endswith(".png"):
            os.remove(os.path.join(folder, name))

    for frame in range(FRAMES):
        # White background grows out from behind the card
        g = smooth(frame / 5)
        left, top = round(CARD_X * (1 - g)), round(CARD_Y * (1 - g))
        right = round(CARD_X + CARD_W + (W - CARD_X - CARD_W) * g)
        bottom = round(CARD_Y + CARD_H + (H - CARD_Y - CARD_H) * g)
        pixels = [[1 if left <= x < right and top <= y < bottom else None for x in range(W)] for y in range(H)]
        if frame == 0:
            for y in range(CARD_H):
                pixels[CARD_Y + y][CARD_X:CARD_X + CARD_W] = card[y]
        else:
            draw_die(pixels, points, faces, frame)
            draw_letters(pixels, letters, frame)
        save(os.path.join(folder, f"{frame + 1}.png"), pixels)

    # The last frame stays up while the app loads
    save(os.path.join(ASSETS, "launchImage.png"), pixels)
    print(f"Drew {FRAMES} frames, {len(letters)} letters, {len(faces)} faces")


main()
