#!/usr/bin/env python3
"""Count fluid-tinted and chest-tinted pixels in a DimStorage screenshot.

usage: shot_pixels.py <png> water          the tank's interior region
       shot_pixels.py <png> water-box <x0> <y0> <x1> <y1>
                                          the fluid-tinted pixels inside an arbitrary box
       shot_pixels.py <png> water-hotbar   the water bucket icon in the hotbar
       shot_pixels.py <png> region         the frame size and the region box
       shot_pixels.py <png> top            the topmost fluid row in the region
       shot_pixels.py <png> chest-bbox <empty.png>
                                          the chest's drawn box (x0 y0 x1 y1)
       shot_pixels.py <png> chest <empty.png> <x0> <y0> <x1> <y1>
                                          the chest's pixels inside that box
       shot_pixels.py <png> diff <other.png> <x0> <y0> <x1> <y1>
                                          how many pixels differ from other.png
       shot_pixels.py <png> brown <empty.png> <x0> <y0> <x1> <y1>
                                          the wood-brown pixels inside that box
       shot_pixels.py <png> lamps <empty.png> <x0> <y0> <x1> <y1>
                                          the indicator lamp pixels as
                                          "green blue red" counts
       shot_pixels.py <png> lamps-bbox <empty.png> <x0> <y0> <x1> <y1>
                                          each lamp colour's box, one
                                          "colour x0 y0 x1 y1" per line
       shot_pixels.py <png> lamps-outside <empty.png> <x0> <y0> <x1> <y1>
                                          <lx0> <ly0> <lx1> <ly1>
                                          lamp-coloured pixels outside the lamp box
                                          (26.4.1's vanilla chest is a red gift box)

The tank region is the frame's central 60x60 box. The harness stands two
blocks from the tank's north face (three from its centre) and aims at it, so
the block's projected half-extent is 60/tan(fov/2) pixels: at least 42 for
any fov up to 110 degrees. The 30-pixel half box is therefore inside the
block's screen bounds, and the hotbar's water bucket icon cannot reach it
(the hotbar row is the bottom quarter, the region the middle of the frame).

The water rule is calibrated from the frames this harness measured at pin
7ec3f5b. `fluid_box` draws the water still sprite tinted 0x3F76E4 through the
game's translucent fluid material, so inside the dark tank shell the result
is a dim blue (34,47,72): the blue channel sits well above green and green
above red, while the tank's grey metal (63,63,63) and the stone backdrop
have all three equal. The still-water sprite animates, so the rule also
accepts a frame whose blue leads BOTH other channels by a wide margin
(measured (63,62,148) in run 50934508236, where the narrow rule read 0 on a
tank that visibly held water). The hotbar gate uses a tighter rule for the water
bucket icon's bright (68,111,233), which no shaded world pixel matches, so
it proves the icon is water-tinted while the tank region stays clear of it.

The chest modes compare a frame with the same view's empty frame (the cell
before the block was placed): a pixel counts when it changed from the empty
frame (the block is drawn there) AND is neutral grey, which is what the
dimstorage chest model is made of (every texel of its texture has r == g ==
b). A vanilla chest's wood is brown and the harness backdrop is a coloured
wall, so neither can pass the neutral rule; the stone floor is neutral but
unchanged from the empty frame. The box is the caller's: one chest-bbox
call defines the bands for every later frame, so counts stay comparable.
"""
import sys

from PIL import Image


def water(r, g, b):
    # The calibrated dim tint: blue over green over red (34,47,72 at pin 7ec3f5b).
    if b - g >= 18 and g - r >= 8 and b >= 45:
        return True
    # The still-water sprite animates, and some of its frames render blue-dominant
    # with green ~ red: measured (63,62,148) at the End stand in run 50934508236,
    # where the tank visibly held water but the narrow rule counted 0. The tank's
    # metal and the stone backdrop are neutral, and the purple End backdrop is red
    # over green (b - max(r,g) <= 43), while every measured water pixel leads both
    # other channels by >= 79, so a clear blue lead still names water only.
    return b - max(r, g) >= 60 and b >= 60


def bucket(r, g, b):
    return b >= 150 and b - g >= 80 and g - r >= 25


def neutral(r, g, b):
    # The dimstorage chest model's texture is neutral grey; the bounds keep the
    # sky and the black chat shadow out without cutting a shaded chest face.
    return max(r, g, b) - min(r, g, b) <= 6 and 12 <= max(r, g, b) <= 235


def differs(now, before):
    return sum(abs(a - b) for a, b in zip(now, before)) >= 24


def tank_region(width, height):
    half = 30
    return (width // 2 - half, height // 2 - half, width // 2 + half, height // 2 + half)


def hotbar_region(width, height):
    # The hotbar row lives in the bottom quarter at every GUI scale; the tank
    # region above is far from it.
    return (0, height * 3 // 4, width, height)


def matches_in(path, box, rule):
    image = Image.open(path).convert("RGB")
    x0, y0, x1, y1 = box
    raw = image.crop(box).tobytes()
    width = x1 - x0
    return [
        (i // 3 % width + x0, i // 3 // width + y0)
        for i in range(0, len(raw), 3)
        if rule(raw[i], raw[i + 1], raw[i + 2])
    ]


def brown(r, g, b):
    # Vanilla chest wood: red over green over blue. The dimstorage model is
    # neutral grey, so this names the vanilla chest and never ours.
    return r > g + 8 and g > b + 16


def brown_points(path, empty, box):
    image = Image.open(path).convert("RGB")
    base = Image.open(empty).convert("RGB")
    x0, y0, x1, y1 = box
    now = image.crop(box).tobytes()
    was = base.crop(box).tobytes()
    width = x1 - x0
    return [
        (i // 3 % width + x0, i // 3 // width + y0)
        for i in range(0, len(now), 3)
        if differs(now[i : i + 3], was[i : i + 3]) and brown(now[i], now[i + 1], now[i + 2])
    ]


def lamp(r, g, b):
    # The indicator texture's lamps are saturated -- green (72,230,30) and
    # (0,188,0), blue (0,60,255) and (0,49,198), red (214,14,14) and (155,10,10)
    # at rows 0, 2 and 4 -- and the model's light shades them, so the rule is a
    # clear dominant channel, not an exact palette. The chest itself is neutral
    # grey (no dominant channel) and the red wool backdrop is below the chest
    # box, so neither can be mistaken for a lamp.
    high = max(r, g, b)
    if high < 32 or high - min(r, g, b) < 30:
        return None
    # The lamp's dominant channel is at least double each other one
    # (green 230/72/30, blue 255/60/0, red 214/14/14), while vanilla chest
    # wood is brown (red over green over blue) and stays out.
    if g == high and g >= 2 * r and g >= 2 * b:
        return "green"
    if b == high and b >= 2 * r and b >= 2 * g:
        return "blue"
    if r == high and r >= 2 * g and r >= 2 * b:
        return "red"
    return None


def lamp_points(path, empty, box):
    image = Image.open(path).convert("RGB")
    base = Image.open(empty).convert("RGB")
    x0, y0, x1, y1 = box
    now = image.crop(box).tobytes()
    was = base.crop(box).tobytes()
    width = x1 - x0
    found = []
    for i in range(0, len(now), 3):
        if not differs(now[i : i + 3], was[i : i + 3]):
            continue
        kind = lamp(now[i], now[i + 1], now[i + 2])
        if kind:
            found.append((kind, i // 3 % width + x0, i // 3 // width + y0))
    return found


def chest_points(path, empty, box=None):
    image = Image.open(path).convert("RGB")
    base = Image.open(empty).convert("RGB")
    if image.size != base.size:
        raise SystemExit(f"frames differ in size: {path} {image.size} vs {empty} {base.size}")
    if box is None:
        box = (0, 0, *image.size)
    x0, y0, x1, y1 = box
    now = image.crop(box).tobytes()
    was = base.crop(box).tobytes()
    width = x1 - x0
    return [
        (i // 3 % width + x0, i // 3 // width + y0)
        for i in range(0, len(now), 3)
        if differs(now[i : i + 3], was[i : i + 3])
        and neutral(now[i], now[i + 1], now[i + 2])
    ]


def main(argv):
    if len(argv) == 2:
        path, mode = argv
        if mode == "region":
            size = Image.open(path).size
            print(size, tank_region(*size))
            return 0
        image = Image.open(path)
        width, height = image.size
        if mode == "water":
            print(len(matches_in(path, tank_region(width, height), water)))
        elif mode == "water-hotbar":
            print(len(matches_in(path, hotbar_region(width, height), bucket)))
        elif mode == "top":
            rows = [y for _, y in matches_in(path, tank_region(width, height), water)]
            print(min(rows) if rows else "")
        else:
            print(__doc__)
            return 2
        return 0
    if len(argv) == 3 and argv[1] == "chest-bbox":
        points = chest_points(argv[0], argv[2])
        if not points:
            print("")
            return 0
        xs = [x for x, _ in points]
        ys = [y for _, y in points]
        print(f"{min(xs)} {min(ys)} {max(xs) + 1} {max(ys) + 1}")
        return 0
    if len(argv) == 7 and argv[1] == "chest":
        box = tuple(int(value) for value in argv[3:])
        print(len(chest_points(argv[0], argv[2], box)))
        return 0
    if len(argv) == 7 and argv[1] in ("lamps", "lamps-bbox"):
        box = tuple(int(value) for value in argv[3:])
        points = lamp_points(argv[0], argv[2], box)
        if argv[1] == "lamps":
            print(*(sum(1 for kind, _, _ in points if kind == name) for name in ("green", "blue", "red")))
        else:
            for name in ("green", "blue", "red"):
                found = [(x, y) for kind, x, y in points if kind == name]
                if found:
                    xs = [x for x, _ in found]
                    ys = [y for _, y in found]
                    print(name, min(xs), min(ys), max(xs) + 1, max(ys) + 1)
        return 0
    if len(argv) == 11 and argv[1] == "lamps-outside":
        box = tuple(int(value) for value in argv[3:7])
        lamp_box = tuple(int(value) for value in argv[7:11])
        points = [
            (kind, x, y)
            for kind, x, y in lamp_points(argv[0], argv[2], box)
            if not (lamp_box[0] <= x < lamp_box[2] and lamp_box[1] <= y < lamp_box[3])
        ]
        print(*(sum(1 for kind, _, _ in points if kind == name) for name in ("green", "blue", "red")))
        return 0
    if len(argv) == 7 and argv[1] == "brown":
        box = tuple(int(value) for value in argv[3:])
        print(len(brown_points(argv[0], argv[2], box)))
        return 0
    if len(argv) == 6 and argv[1] == "water-box":
        box = tuple(int(value) for value in argv[2:])
        print(len(matches_in(argv[0], box, water)))
        return 0
    if len(argv) == 7 and argv[1] == "diff":
        box = tuple(int(value) for value in argv[3:])
        image = Image.open(argv[0]).convert("RGB")
        other = Image.open(argv[2]).convert("RGB")
        if image.size != other.size:
            raise SystemExit(f"frames differ in size: {argv[0]} {image.size} vs {argv[2]} {other.size}")
        now = image.crop(box).tobytes()
        was = other.crop(box).tobytes()
        print(sum(1 for i in range(0, len(now), 3) if differs(now[i : i + 3], was[i : i + 3])))
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
