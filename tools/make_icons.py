"""Draws every icon the mod shows and writes them as DDS textures.

    python tools/make_icons.py                 write FS25_Taca/icons/*.dds and icon_Taca.dds
    python tools/make_icons.py --sheet out.png also write a labelled contact sheet for review

Each icon is a white pictogram on a transparent background (the mod tints it at draw time),
128 x 128, DXT5 with mipmaps. The mod icon is 512 x 512, DXT1 with mipmaps. Needs Pillow 11.2
or newer (for the DXT encoder). The output is deterministic: running it twice changes nothing.

Icons are drawn on a 100 x 100 grid, y downwards. `spec/assets/icons_spec.lua` checks that
every icon id the mod can ask for has a file here.
"""

import argparse
import io
import math
import struct
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
MOD = ROOT / "FS25_Taca"
ICON_SIZE = 128
MOD_ICON_SIZE = 512
SUPERSAMPLE = 4

ICONS = {}


def icon(*names):
    def register(fn):
        for name in names:
            assert name not in ICONS, name
            ICONS[name] = fn
        return fn

    return register


class Glyph:
    """Drawing on the 100-unit grid. `at` gives a moved and scaled view of the same image."""

    def __init__(self, image, unit, ox=0.0, oy=0.0, k=1.0):
        self.image = image
        self.pen = ImageDraw.Draw(image)
        self.unit = unit
        self.ox, self.oy, self.k = ox, oy, k

    def at(self, ox, oy, k):
        return Glyph(self.image, self.unit, self.ox + ox * self.k, self.oy + oy * self.k, self.k * k)

    def p(self, x, y):
        return ((self.ox + x * self.k) * self.unit, (self.oy + y * self.k) * self.unit)

    def s(self, length):
        return length * self.k * self.unit

    def disc(self, cx, cy, r, fill=255):
        x, y = self.p(cx, cy)
        r = self.s(r)
        self.pen.ellipse((x - r, y - r, x + r, y + r), fill=fill)

    def oval(self, cx, cy, rx, ry, fill=255):
        x, y = self.p(cx, cy)
        rx, ry = self.s(rx), self.s(ry)
        self.pen.ellipse((x - rx, y - ry, x + rx, y + ry), fill=fill)

    def line(self, points, w=8, closed=False, fill=255):
        pts = [self.p(x, y) for x, y in points]
        if closed:
            pts.append(pts[0])
        width = max(1, round(self.s(w)))
        self.pen.line(pts, fill=fill, width=width)
        r = width / 2
        for x, y in pts:
            self.pen.ellipse((x - r, y - r, x + r, y + r), fill=fill)

    def poly(self, points, fill=255):
        self.pen.polygon([self.p(x, y) for x, y in points], fill=fill)

    def rect(self, x0, y0, x1, y1, r=0, fill=255):
        a, b = self.p(x0, y0), self.p(x1, y1)
        self.pen.rounded_rectangle((a[0], a[1], b[0], b[1]), radius=self.s(r), fill=fill)

    def box(self, x0, y0, x1, y1, r=0, w=8):
        a, b = self.p(x0, y0), self.p(x1, y1)
        self.pen.rounded_rectangle(
            (a[0], a[1], b[0], b[1]), radius=self.s(r), outline=255, width=max(1, round(self.s(w)))
        )

    def ring(self, cx, cy, r, w=8):
        self.disc(cx, cy, r + w / 2)
        self.disc(cx, cy, r - w / 2, fill=0)

    def arc(self, cx, cy, r, a0, a1, w=8):
        """Angles in degrees, 0 = east, growing clockwise on screen."""
        steps = max(2, int(abs(a1 - a0) / 4))
        pts = []
        for i in range(steps + 1):
            a = math.radians(a0 + (a1 - a0) * i / steps)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
        self.line(pts, w)

    def half(self, cx, cy, rx, ry, a0, a1, fill=255):
        """A filled slice of an ellipse between two angles, closed by its chord."""
        pts = []
        for i in range(41):
            a = math.radians(a0 + (a1 - a0) * i / 40)
            pts.append((cx + rx * math.cos(a), cy + ry * math.sin(a)))
        self.poly(pts, fill)

    def head(self, x, y, angle, size):
        """A filled arrowhead with its tip at (x, y), pointing along `angle`."""
        a = math.radians(angle)
        back = (x - size * math.cos(a), y - size * math.sin(a))
        side = (-math.sin(a) * size * 0.7, math.cos(a) * size * 0.7)
        self.poly([(x, y), (back[0] + side[0], back[1] + side[1]), (back[0] - side[0], back[1] - side[1])])

    def arrow(self, x0, y0, x1, y1, w=8, size=16):
        angle = math.degrees(math.atan2(y1 - y0, x1 - x0))
        a = math.radians(angle)
        self.line([(x0, y0), (x1 - size * 0.8 * math.cos(a), y1 - size * 0.8 * math.sin(a))], w)
        self.head(x1, y1, angle, size)

    def cross(self, cx, cy, size, w=8):
        self.line([(cx - size, cy - size), (cx + size, cy + size)], w)
        self.line([(cx + size, cy - size), (cx - size, cy + size)], w)

    def plus(self, cx, cy, size, w=8):
        self.line([(cx - size, cy), (cx + size, cy)], w)
        self.line([(cx, cy - size), (cx, cy + size)], w)

    def wheel(self, cx, cy, r, w=7):
        self.disc(cx, cy, r + w / 2 + 3, fill=0)
        self.ring(cx, cy, r, w)
        self.disc(cx, cy, r * 0.3)


# ---- shared shapes ---------------------------------------------------------------------


def steering(g):
    g.ring(50, 50, 38, 9)
    g.line([(14, 46), (50, 52), (86, 46)], 8)
    g.line([(50, 52), (50, 86)], 8)
    g.disc(50, 52, 10)


def eye(g):
    top = [(6 + 88 * t, 50 - 30 * math.sin(math.pi * t)) for t in [i / 20 for i in range(21)]]
    bottom = [(94 - 88 * t, 50 + 30 * math.sin(math.pi * t)) for t in [i / 20 for i in range(21)]]
    g.line(top + bottom, 7, closed=True)
    g.disc(50, 50, 13)


def bust(g):
    g.disc(50, 28, 17)
    g.half(50, 90, 36, 38, 180, 360)


def walker(g):
    g.disc(54, 14, 10)
    g.line([(53, 32), (47, 58)], 10)
    g.line([(53, 34), (36, 50)], 7)
    g.line([(53, 34), (70, 46)], 7)
    g.line([(47, 58), (60, 72), (62, 90)], 8)
    g.line([(47, 58), (36, 74), (26, 88)], 8)


def tractor(g):
    g.rect(44, 42, 90, 62, 3)
    g.line([(20, 50), (24, 16), (52, 16), (52, 46)], 7)
    g.line([(82, 42), (82, 26)], 6)
    g.wheel(30, 66, 21, 8)
    g.wheel(78, 74, 12, 7)


def rake(g):
    g.line([(14, 30), (86, 30)], 10)
    g.line([(50, 30), (50, 8)], 8)
    for x in (20, 40, 60, 80):
        g.line([(x, 30), (x, 80)], 7)


def links(g):
    g.box(6, 32, 58, 68, 18, 8)
    g.box(42, 32, 94, 68, 18, 8)


def door_in(g):
    g.line([(56, 12), (86, 12), (86, 88), (56, 88)], 8)
    g.arrow(8, 50, 64, 50, 9, 20)


def gauge(g):
    g.arc(50, 64, 40, 180, 360, 9)
    g.line([(50, 64), (72, 38)], 8)
    g.disc(50, 64, 8)


def clock(g, cx, cy, r):
    g.ring(cx, cy, r, 8)
    g.line([(cx, cy - r * 0.55), (cx, cy), (cx + r * 0.45, cy + r * 0.25)], 7)


def bubble(g):
    g.box(8, 10, 92, 68, 14, 8)
    g.poly([(24, 64), (46, 64), (22, 92)])


def star_points(cx, cy, outer, inner):
    pts = []
    for i in range(10):
        r = outer if i % 2 == 0 else inner
        a = math.radians(-90 + i * 36)
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def sprout(g):
    g.line([(50, 92), (50, 48)], 8)
    g.poly([(50, 58), (30, 54), (10, 28), (36, 30)])
    g.poly([(50, 58), (70, 54), (90, 28), (64, 30)])


def plough(g):
    g.line([(8, 22), (92, 22)], 9)
    for x in (16, 44, 72):
        g.poly([(x, 24), (x + 22, 24), (x + 4, 62)])
    g.line([(8, 84), (92, 84)], 7)


def mower(g):
    for x in (10, 22, 34):
        g.line([(x, 86), (x + 3, 32)], 6)
    g.line([(46, 72), (54, 56), (62, 72), (70, 56), (78, 72), (86, 56), (94, 72)], 7)
    g.line([(6, 90), (94, 90)], 6)


# ---- commands ---------------------------------------------------------------------------


@icon("close")
def _(g):
    g.cross(50, 50, 28, 13)


@icon("cancel")
def _(g):
    g.ring(50, 50, 40, 8)
    g.cross(50, 50, 16, 9)


@icon("more")
def _(g):
    for x in (20, 50, 80):
        g.disc(x, 50, 10)


@icon("actions")
def _(g):
    for y in (22, 50, 78):
        for x in (22, 50, 78):
            g.rect(x - 10, y - 10, x + 10, y + 10, 3)


@icon("pause")
def _(g):
    g.rect(24, 18, 42, 82, 4)
    g.rect(58, 18, 76, 82, 4)


@icon("stop")
def _(g):
    pts = [(50 + 44 * math.cos(math.radians(22.5 + 45 * i)), 50 + 44 * math.sin(math.radians(22.5 + 45 * i))) for i in range(8)]
    g.line(pts, 9, closed=True)
    g.rect(33, 33, 67, 67, 4)


@icon("engine")
def _(g):
    g.arc(50, 54, 34, -55, 235, 10)
    g.line([(50, 10), (50, 50)], 10)


@icon("faster")
def _(g):
    g.line([(22, 48), (50, 20), (78, 48)], 12)
    g.line([(22, 82), (50, 54), (78, 82)], 12)


@icon("slower")
def _(g):
    g.line([(22, 18), (50, 46), (78, 18)], 12)
    g.line([(22, 52), (50, 80), (78, 52)], 12)


@icon("speed")
def _(g):
    gauge(g.at(0, -4, 1))


@icon("cruise")
def _(g):
    gauge(g.at(0, -14, 1))
    g.line([(16, 84), (84, 84)], 9)


@icon("lights")
def _(g):
    g.half(52, 50, 34, 34, -90, 90)
    for y in (24, 50, 76):
        g.line([(8, y), (38, y)], 8)


@icon("beacon")
def _(g):
    g.half(50, 68, 24, 30, 180, 360)
    g.rect(18, 70, 82, 84, 4)
    g.line([(50, 6), (50, 22)], 8)
    g.line([(14, 22), (24, 34)], 8)
    g.line([(86, 22), (76, 34)], 8)


@icon("direction")
def _(g):
    g.arrow(30, 88, 30, 10, 10, 22)
    g.arrow(70, 12, 70, 90, 10, 22)


@icon("camera")
def _(g):
    g.box(8, 28, 92, 84, 10, 8)
    g.rect(34, 16, 66, 30, 4)
    g.ring(50, 56, 15, 8)


@icon("look_behind")
def _(g):
    g.line([(28, 90), (28, 44)], 10)
    g.arc(50, 44, 22, 180, 360, 10)
    g.line([(72, 44), (72, 66)], 10)
    g.head(72, 92, 90, 26)


@icon("mode_drive")
def _(g):
    steering(g)


@icon("mode_look")
def _(g):
    eye(g)


@icon("mode_tool")
def _(g):
    g.rect(18, 76, 82, 92, 5)
    g.line([(50, 78), (62, 36)], 10)
    g.disc(64, 26, 15)


@icon("mode_walk")
def _(g):
    walker(g)


@icon("tool_axes")
def _(g):
    for x, y in ((50, 6), (50, 94), (6, 50), (94, 50)):
        g.arrow(50, 50, x, y, 8, 18)


@icon("walk_faster")
def _(g):
    walker(g.at(-14, 0, 1))
    g.line([(68, 44), (82, 30), (96, 44)], 9)
    g.line([(68, 68), (82, 54), (96, 68)], 9)


@icon("walk_slower")
def _(g):
    walker(g.at(-14, 0, 1))
    g.line([(68, 32), (82, 46), (96, 32)], 9)
    g.line([(68, 56), (82, 70), (96, 56)], 9)


@icon("smart")
def _(g):
    g.box(38, 28, 82, 96, 21, 8)
    g.line([(40, 56), (80, 56)], 6)
    g.line([(60, 30), (60, 56)], 6)
    g.line([(30, 24), (18, 12)], 8)
    g.line([(48, 16), (48, 4)], 8)
    g.line([(24, 42), (8, 42)], 8)


@icon("auto_steer")
def _(g):
    steering(g.at(0, 0, 0.74))
    g.line([(58, 76), (72, 90), (96, 58)], 10)


@icon("guide_lines")
def _(g):
    g.line([(20, 92), (20, 34)], 8)
    g.line([(80, 92), (80, 34)], 8)
    g.arrow(50, 92, 50, 6, 9, 24)


@icon("worker")
def _(g):
    bust(g)


@icon("worker_send")
def _(g):
    bust(g.at(-10, 14, 0.82))
    g.arrow(56, 22, 98, 22, 9, 18)


@icon("worker_stop")
def _(g):
    bust(g.at(-10, 14, 0.82))
    g.rect(66, 8, 94, 36, 4)


@icon("work_start")
def _(g):
    g.ring(50, 50, 40, 8)
    g.poly([(40, 28), (40, 72), (74, 50)])


@icon("work_stop")
def _(g):
    g.ring(50, 50, 40, 8)
    g.rect(34, 34, 66, 66, 4)


@icon("work")
def _(g):
    rake(g)


@icon("tool_lower")
def _(g):
    g.arrow(50, 6, 50, 70, 12, 28)
    g.line([(10, 86), (90, 86)], 10)


@icon("tool_fold")
def _(g):
    g.arrow(4, 50, 40, 50, 9, 20)
    g.arrow(96, 50, 60, 50, 9, 20)
    g.line([(50, 18), (50, 82)], 10)


@icon("tool_power")
def _(g):
    g.arc(50, 54, 30, -20, 250, 10)
    g.head(55, 20, 340, 22)
    g.disc(50, 54, 9)


@icon("tool_unload")
def _(g):
    g.line([(10, 44), (58, 14), (76, 42), (28, 72)], 8, closed=True)
    for x, y in ((80, 62), (88, 78), (72, 82)):
        g.disc(x, y, 6)


@icon("tool_pipe")
def _(g):
    g.line([(24, 92), (24, 40), (72, 20)], 14)
    for x, y in ((84, 40), (86, 58), (82, 76)):
        g.disc(x, y, 6)


@icon("tool_cover")
def _(g):
    g.line([(10, 40), (10, 68), (90, 68), (90, 40)], 9)
    g.arc(50, 56, 43, 202, 338, 9)
    g.wheel(30, 82, 10, 6)
    g.wheel(70, 82, 10, 6)


@icon("tool_attach", "attach")
def _(g):
    links(g)


@icon("tool_next")
def _(g):
    rake(g.at(0, 14, 0.72))
    g.line([(78, 30), (96, 50), (78, 70)], 10)


@icon("fleet_next")
def _(g):
    tractor(g.at(-4, 16, 0.76))
    g.line([(80, 30), (96, 50), (80, 70)], 10)


@icon("fleet_prev")
def _(g):
    tractor(g.at(26, 16, 0.76))
    g.line([(20, 30), (4, 50), (20, 70)], 10)


@icon("fleet_enter", "enter")
def _(g):
    door_in(g)


@icon("fleet_leave")
def _(g):
    g.line([(44, 12), (14, 12), (14, 88), (44, 88)], 8)
    g.arrow(36, 50, 94, 50, 9, 20)


@icon("fleet_picker")
def _(g):
    for x in (12, 56):
        for y in (12, 56):
            g.rect(x, y, x + 32, y + 32, 6)


@icon("foot_enter")
def _(g):
    walker(g.at(-20, 4, 0.94))
    g.line([(70, 12), (92, 12), (92, 88), (70, 88)], 8)
    g.arrow(48, 50, 82, 50, 8, 16)


@icon("board")
def _(g):
    g.box(6, 12, 94, 88, 8, 7)
    for x, tops in ((17, (24, 46)), (40, (24, 46, 68)), (63, (24,))):
        for y in tops:
            g.rect(x, y, x + 20, y + 14, 3)


@icon("wheel")
def _(g):
    for i in range(8):
        a = math.radians(-90 + 45 * i)
        g.disc(50 + 37 * math.cos(a), 50 + 37 * math.sin(a), 9)
    g.disc(50, 50, 11)


@icon("settings")
def _(g):
    pts = []
    for tooth in range(8):
        centre = tooth * 45
        for offset, r in ((-15, 33), (-9, 45), (9, 45), (15, 33)):
            a = math.radians(centre + offset)
            pts.append((50 + r * math.cos(a), 50 + r * math.sin(a)))
    g.poly(pts)
    g.disc(50, 50, 15, fill=0)


@icon("save")
def _(g):
    g.line([(12, 12), (70, 12), (88, 30), (88, 88), (12, 88)], 8, closed=True)
    g.rect(30, 12, 62, 34, 2)
    g.rect(28, 54, 72, 88, 3)


@icon("time_faster")
def _(g):
    clock(g, 40, 58, 32)
    g.plus(84, 18, 11, 8)


@icon("time_slower")
def _(g):
    clock(g, 40, 58, 32)
    g.line([(73, 18), (95, 18)], 8)


@icon("dismiss")
def _(g):
    g.box(8, 18, 92, 82, 10, 8)
    g.cross(50, 50, 13, 9)


@icon("field_show")
def _(g):
    g.disc(50, 34, 24)
    g.poly([(29, 46), (71, 46), (50, 82)])
    g.disc(50, 34, 10, fill=0)
    g.line([(22, 92), (78, 92)], 7)


@icon("speech_read")
def _(g):
    bubble(g)
    g.line([(26, 30), (74, 30)], 7)
    g.line([(26, 48), (58, 48)], 7)


@icon("speech_again")
def _(g):
    bubble(g)
    g.arc(50, 42, 13, 0, 250, 6)
    g.head(54, 26, 340, 11)


@icon("voice_listen")
def _(g):
    g.rect(37, 6, 63, 58, 13)
    g.arc(50, 46, 27, 0, 180, 8)
    g.line([(50, 73), (50, 90)], 8)
    g.line([(32, 92), (68, 92)], 8)


# ---- state marks, badges ------------------------------------------------------------------


@icon("mark_disabled")
def _(g):
    g.ring(50, 50, 38, 11)
    g.line([(24, 24), (76, 76)], 11)


@icon("mark_urgent")
def _(g):
    g.line([(50, 12), (50, 58)], 17)
    g.disc(50, 84, 10)


@icon("mark_ok")
def _(g):
    g.line([(12, 54), (38, 80), (88, 22)], 15)


@icon("mark_selected")
def _(g):
    g.ring(50, 50, 38, 10)
    g.disc(50, 50, 20)


@icon("badge_circle")
def _(g):
    g.disc(50, 50, 44)


@icon("badge_square")
def _(g):
    g.rect(9, 9, 91, 91, 5)


@icon("badge_triangle")
def _(g):
    g.poly([(50, 6), (95, 88), (5, 88)])


@icon("badge_diamond")
def _(g):
    g.poly([(50, 3), (97, 50), (50, 97), (3, 50)])


@icon("badge_star", "tag_star")
def _(g):
    g.poly(star_points(50, 53, 50, 21))


@icon("badge_cross")
def _(g):
    g.rect(35, 5, 65, 95, 4)
    g.rect(5, 35, 95, 65, 4)


# ---- vehicle tags -------------------------------------------------------------------------


@icon("tag_tractor")
def _(g):
    tractor(g)


@icon("tag_harvester")
def _(g):
    g.poly([(26, 26), (72, 26), (80, 62), (26, 62)])
    g.poly([(52, 30), (68, 30), (72, 46), (52, 46)], fill=0)
    g.poly([(78, 54), (98, 70), (98, 82), (78, 82)])
    g.line([(34, 26), (8, 10)], 8)
    g.wheel(50, 72, 17, 8)
    g.wheel(20, 78, 10, 6)


@icon("tag_trailer")
def _(g):
    g.line([(8, 22), (12, 60), (74, 60), (78, 22)], 9)
    g.line([(74, 58), (96, 58)], 7)
    g.wheel(30, 76, 12, 7)
    g.wheel(58, 76, 12, 7)


@icon("tag_seeder")
def _(g):
    g.poly([(20, 10), (80, 10), (66, 42), (34, 42)])
    g.line([(12, 52), (88, 52)], 9)
    for x in (20, 40, 60, 80):
        g.line([(x, 52), (x, 72)], 6)
        g.disc(x, 88, 5)


@icon("tag_sprayer")
def _(g):
    g.oval(50, 28, 28, 19)
    g.line([(50, 44), (50, 60)], 8)
    g.line([(4, 60), (96, 60)], 8)
    for x in (16, 39, 61, 84):
        g.line([(x, 68), (x - 7, 88)], 4)
        g.line([(x, 68), (x + 7, 88)], 4)


@icon("tag_plough", "field_plough")
def _(g):
    plough(g)


@icon("tag_loader")
def _(g):
    g.rect(14, 46, 58, 66, 3)
    g.line([(18, 48), (20, 22), (44, 22), (44, 46)], 7)
    g.line([(46, 50), (78, 26)], 9)
    g.poly([(74, 10), (98, 16), (92, 44), (76, 36)])
    g.wheel(26, 76, 15, 7)
    g.wheel(62, 80, 11, 6)


@icon("tag_truck")
def _(g):
    g.rect(4, 26, 60, 66, 3)
    g.poly([(64, 38), (82, 38), (96, 54), (96, 66), (64, 66)])
    g.poly([(70, 44), (80, 44), (88, 54), (70, 54)], fill=0)
    for x in (20, 44, 80):
        g.wheel(x, 74, 10, 6)


@icon("tag_mower", "field_mow")
def _(g):
    mower(g)


@icon("tag_baler")
def _(g):
    g.ring(50, 46, 36, 8)
    g.arc(50, 46, 20, 0, 270, 7)
    g.disc(50, 46, 6)
    g.line([(10, 92), (90, 92)], 7)


@icon("tag_car")
def _(g):
    g.poly([(6, 56), (22, 52), (34, 32), (66, 32), (80, 52), (94, 58), (94, 72), (6, 72)])
    g.poly([(38, 39), (48, 39), (48, 52), (30, 52)], fill=0)
    g.poly([(53, 39), (62, 39), (71, 52), (53, 52)], fill=0)
    g.wheel(28, 74, 11, 6)
    g.wheel(72, 74, 11, 6)


# ---- worker jobs --------------------------------------------------------------------------


@icon("job_field")
def _(g):
    g.box(6, 12, 94, 88, 8, 7)
    for x in (28, 50, 72):
        g.line([(x, 28), (x, 72)], 7)


@icon("job_drive")
def _(g):
    g.disc(16, 84, 9)
    for x, y in ((32, 78), (46, 70), (56, 58), (62, 46)):
        g.disc(x, y, 5)
    pin = g.at(44, -4, 0.52)
    pin.disc(50, 34, 24)
    pin.poly([(29, 46), (71, 46), (50, 82)])
    pin.disc(50, 34, 10, fill=0)


@icon("job_deliver")
def _(g):
    g.box(6, 42, 56, 90, 5, 8)
    g.line([(8, 58), (54, 58)], 6)
    g.arrow(48, 22, 96, 22, 9, 20)


@icon("job_other")
def _(g):
    g.box(18, 14, 82, 92, 8, 8)
    g.rect(36, 6, 64, 24, 4)
    g.line([(34, 58), (46, 70), (66, 44)], 9)


# ---- attention ----------------------------------------------------------------------------


@icon("attn_done")
def _(g):
    g.ring(50, 50, 40, 8)
    g.line([(30, 52), (44, 66), (70, 36)], 10)


@icon("attn_worker")
def _(g):
    bust(g.at(-10, 14, 0.82))
    g.line([(82, 8), (82, 38)], 11)
    g.disc(82, 56, 7)


@icon("attn_fuel")
def _(g):
    g.rect(14, 14, 58, 90, 5)
    g.rect(23, 24, 49, 44, 2, fill=0)
    g.line([(58, 44), (74, 44), (82, 54), (82, 78)], 7)
    g.line([(74, 22), (82, 32), (82, 54)], 7)


@icon("attn_fill_seed")
def _(g):
    for x, y in ((28, 62), (52, 32), (76, 64)):
        g.oval(x, y, 13, 20)
        g.line([(x, y - 12), (x, y + 12)], 4, fill=0)


@icon("attn_fill_spray")
def _(g):
    g.poly([(38, 6), (62, 6), (68, 28), (32, 28)])
    for y, xs in ((46, (38, 50, 62)), (64, (28, 43, 57, 72)), (82, (18, 34, 50, 66, 82))):
        for x in xs:
            g.disc(x, y, 5)


@icon("attn_fill_fertiliser")
def _(g):
    g.rect(38, 6, 62, 20, 2)
    g.poly([(28, 22), (72, 22), (86, 92), (14, 92)])
    g.rect(45, 38, 55, 78, 0, fill=0)
    g.rect(30, 53, 70, 63, 0, fill=0)


@icon("attn_full")
def _(g):
    g.line([(12, 42), (22, 90), (78, 90), (88, 42)], 9)
    g.half(50, 42, 36, 34, 180, 360)


@icon("attn_damage")
def _(g):
    g.line([(26, 76), (64, 38)], 16)
    g.disc(72, 28, 22)
    g.poly([(70, 30), (80, 0), (100, 0), (100, 22)], fill=0)


@icon("attn_food")
def _(g):
    g.half(50, 52, 42, 38, 0, 180)
    for x, y, r in ((34, 40, 10), (52, 32, 12), (68, 40, 10)):
        g.disc(x, y, r)


@icon("attn_water")
def _(g):
    g.disc(50, 62, 30)
    g.poly([(50, 4), (23, 49), (77, 49)])


# ---- field advice ---------------------------------------------------------------------------


@icon("field_lime")
def _(g):
    g.poly([(24, 6), (76, 6), (62, 30), (38, 30)])
    for y, xs in ((46, (36, 50, 64)), (62, (24, 41, 59, 76))):
        for x in xs:
            g.disc(x, y, 5)
    g.line([(8, 86), (92, 86)], 9)


@icon("field_cultivate")
def _(g):
    g.line([(12, 18), (88, 18)], 10)
    for x in (24, 42, 60, 78):
        g.line([(x, 18), (x, 52), (x - 10, 68)], 7)
    g.line([(8, 88), (92, 88)], 8)


@icon("field_sow")
def _(g):
    g.arrow(50, 4, 50, 56, 10, 24)
    g.line([(8, 68), (92, 68)], 8)
    for x in (22, 50, 78):
        g.disc(x, 86, 6)


@icon("field_harvest")
def _(g):
    g.line([(50, 94), (50, 14)], 7)
    for y in (26, 42, 58, 74):
        g.line([(50, y + 10), (32, y - 6)], 9)
        g.line([(50, y + 10), (68, y - 6)], 9)
    g.line([(50, 20), (50, 6)], 9)


@icon("field_weed")
def _(g):
    sprout(g.at(-10, 14, 0.86))
    g.cross(82, 20, 12, 9)


@icon("field_fertilise")
def _(g):
    sprout(g.at(-10, 14, 0.86))
    g.plus(82, 20, 13, 9)


@icon("field_wait")
def _(g):
    g.line([(20, 10), (80, 10)], 9)
    g.line([(20, 90), (80, 90)], 9)
    g.line([(26, 12), (50, 50), (74, 12)], 7)
    g.line([(26, 88), (50, 50), (74, 88)], 7)
    g.poly([(36, 86), (50, 66), (64, 86)])


# ---- notices --------------------------------------------------------------------------------


@icon("attention")
def _(g):
    g.line([(50, 10), (92, 86), (8, 86)], 8, closed=True)
    g.line([(50, 38), (50, 58)], 9)
    g.disc(50, 72, 6)


@icon("info")
def _(g):
    g.ring(50, 50, 40, 8)
    g.disc(50, 30, 7)
    g.line([(50, 46), (50, 72)], 10)


# ---- output -----------------------------------------------------------------------------------


def render_mask(draw_fn, size):
    big = size * SUPERSAMPLE
    mask = Image.new("L", (big, big), 0)
    draw_fn(Glyph(mask, big / 100.0))
    return mask.resize((size, size), Image.LANCZOS)


def render_icon(name):
    mask = render_mask(ICONS[name], ICON_SIZE)
    image = Image.new("RGBA", (ICON_SIZE, ICON_SIZE), (255, 255, 255, 0))
    image.putalpha(mask)
    return image


def render_mod_icon():
    size = MOD_ICON_SIZE
    image = Image.new("RGB", (size, size), (18, 62, 48))

    def wheel(g):
        steering(g.at(8, 6, 0.74))

    def pointer(g):
        g.poly([(56, 50), (56, 96), (68, 85), (77, 100), (86, 95), (77, 81), (93, 79)])

    def pointer_edge(g):
        g.line([(56, 50), (56, 96), (68, 85), (77, 100), (86, 95), (77, 81), (93, 79)], 7, closed=True)

    image.paste((255, 255, 255), mask=render_mask(wheel, size))
    image.paste((18, 62, 48), mask=render_mask(pointer_edge, size))
    image.paste((255, 176, 46), mask=render_mask(pointer, size))
    return image


def dxt_block_bytes(image, pixel_format):
    buffer = io.BytesIO()
    image.save(buffer, "DDS", pixel_format=pixel_format)
    return buffer.getvalue()[128:]


def dds_bytes(image, pixel_format):
    """A DDS file with a full mipmap chain. Pillow encodes each level; the header is ours."""
    width, height = image.size
    block = 8 if pixel_format == "DXT1" else 16
    levels = []
    level = image
    while True:
        w, h = level.size
        padded = level if (w >= 4 and h >= 4) else level.resize((max(4, w), max(4, h)), Image.NEAREST)
        data = dxt_block_bytes(padded, pixel_format)
        assert len(data) == max(1, w // 4) * max(1, h // 4) * block, (w, h, len(data))
        levels.append(data)
        if w == 1 and h == 1:
            break
        level = level.resize((max(1, w // 2), max(1, h // 2)), Image.LANCZOS)

    flags = 0x1 | 0x2 | 0x4 | 0x1000 | 0x20000 | 0x80000
    pixel = struct.pack("<II4s5I", 32, 0x4, pixel_format.encode("ascii"), 0, 0, 0, 0, 0)
    header = struct.pack("<7I", 124, flags, height, width, len(levels[0]), 0, len(levels))
    header += b"\0" * 44 + pixel + struct.pack("<5I", 0x8 | 0x1000 | 0x400000, 0, 0, 0, 0)
    assert len(header) == 124
    return b"DDS " + header + b"".join(levels)


def write_if_changed(path, data):
    if path.exists() and path.read_bytes() == data:
        return False
    path.write_bytes(data)
    return True


def contact_sheet(path):
    names = sorted(ICONS)
    columns, cell, label = 10, 128, 16
    rows = (len(names) + columns - 1) // columns
    sheet = Image.new("RGB", (columns * cell, rows * (cell + label)), (32, 36, 40))
    pen = ImageDraw.Draw(sheet)
    for index, name in enumerate(names):
        x, y = (index % columns) * cell, (index // columns) * (cell + label)
        tile = render_icon(name).resize((cell - 24, cell - 24), Image.LANCZOS)
        sheet.paste((255, 255, 255), (x + 12, y + 6), tile.getchannel("A"))
        pen.text((x + 4, y + cell - 12), name, fill=(170, 200, 220))
    sheet.save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--sheet", help="also write a labelled PNG contact sheet to this path")
    args = parser.parse_args()

    folder = MOD / "icons"
    folder.mkdir(exist_ok=True)
    wanted = {name + ".dds" for name in ICONS}
    changed = 0
    for name in sorted(ICONS):
        changed += write_if_changed(folder / (name + ".dds"), dds_bytes(render_icon(name), "DXT5"))
    stale = sorted(p.name for p in folder.glob("*.dds") if p.name not in wanted)
    for name in stale:
        (folder / name).unlink()
    changed += write_if_changed(MOD / "icon_Taca.dds", dds_bytes(render_mod_icon(), "DXT1"))
    print(f"{len(ICONS)} icons, {changed} files written, {len(stale)} stale files removed")
    if args.sheet:
        contact_sheet(args.sheet)
        print(f"contact sheet: {args.sheet}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
