import math
import pathlib
import struct
import zlib

ROOT = pathlib.Path(__file__).resolve().parent.parent / "assets" / "core"


def chunk(kind: bytes, data: bytes) -> bytes:
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)


def make_png(width: int, height: int, pixel) -> bytes:
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        for x in range(width):
            raw.extend(bytes(pixel(x, y, width, height)))
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")


def make_icon(png: bytes, size: int) -> bytes:
    header = struct.pack("<HHH", 0, 1, 1)
    entry = struct.pack("<BBBBHHII", size, size, 0, 0, 1, 32, len(png), 22)
    return header + entry + png


def write_wallpaper() -> None:
    def pixel(x, y, width, height):
        t = (x + y) / (width + height)
        return (int(245 - 30 * t), int(247 - 35 * t), int(252 - 20 * t))

    data = make_png(64, 36, pixel)
    target = ROOT / "wallpaper" / "base.png"
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(data)


def write_icons() -> None:
    colors = {
        "recycle-bin": (86, 184, 143),
        "this-pc": (94, 156, 255),
        "explorer": (75, 155, 236),
        "edge": (0, 120, 212),
        "chrome": (234, 96, 83),
        "vscode": (47, 129, 225),
        "terminal": (40, 44, 54),
        "folder": (244, 180, 65),
        "file": (150, 160, 175),
    }
    target_dir = ROOT / "icons"
    target_dir.mkdir(parents=True, exist_ok=True)
    for name, color in colors.items():
        def pixel(x, y, width, height, color=color):
            dx = x - width / 2 + 0.5
            dy = y - height / 2 + 0.5
            radius = min(width, height) / 2 - 1
            if dx * dx + dy * dy <= radius * radius:
                return color
            return (255, 255, 255)

        png = make_png(32, 32, pixel)
        (target_dir / f"{name}.ico").write_bytes(make_icon(png, 32))


def write_cursor() -> None:
    def pixel(x, y, width, height):
        if x < 16 and y < 16 and x + y < 20:
            return (30, 30, 34)
        return (255, 255, 255)

    png = make_png(32, 32, pixel)
    target = ROOT / "cursors" / "arrow.cur"
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(make_icon(png, 32))


def write_sound() -> None:
    sample_rate = 8000
    duration = 0.18
    samples = int(sample_rate * duration)
    frames = bytearray()
    for index in range(samples):
        value = int(6000 * math.sin(2 * math.pi * 880 * index / sample_rate))
        frames.extend(struct.pack("<h", value))
    header = b"RIFF" + struct.pack("<I", 36 + len(frames)) + b"WAVE"
    header += b"fmt " + struct.pack("<IHHIIHH", 16, 1, 1, sample_rate, sample_rate * 2, 2, 16)
    header += b"data" + struct.pack("<I", len(frames))
    target = ROOT / "sounds" / "notify.wav"
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(header + bytes(frames))


def write_colors() -> None:
    target = ROOT / "colors" / "light.json"
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text('{"background":"#F5F7FA","foreground":"#1D1D1F","accent":"#0A84FF"}\n', encoding="utf-8")


if __name__ == "__main__":
    write_wallpaper()
    write_icons()
    write_cursor()
    write_sound()
    write_colors()
    print(f"assets generated at {ROOT}")
