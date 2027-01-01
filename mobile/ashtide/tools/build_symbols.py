"""Draws the infinity sign, which the game's fonts lack and a browser cannot borrow from the system. Needs fonttools."""
from math import cos, pi, sin
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen


def ring(pen, cx, cy, rx, ry, turn):
    pts = [(round(cx + rx * cos(turn * i * pi / 24)), round(cy + ry * sin(turn * i * pi / 24))) for i in range(48)]
    pen.moveTo(pts[0])
    for p in pts[1:]:
        pen.lineTo(p)
    pen.closePath()


sign = TTGlyphPen(None)
for x in (270, 630):
    ring(sign, x, 350, 220, 190, -1)
    ring(sign, x, 350, 130, 100, 1)
fb = FontBuilder(1000, isTTF=True)
fb.setupGlyphOrder([".notdef", "infinity"])
fb.setupCharacterMap({0x221E: "infinity"})
fb.setupGlyf({".notdef": TTGlyphPen(None).glyph(), "infinity": sign.glyph()})
fb.setupHorizontalMetrics({".notdef": (500, 0), "infinity": (900, 50)})
fb.setupHorizontalHeader(ascent=900, descent=-200)
fb.setupNameTable({"familyName": "Wrath Symbols", "styleName": "Regular"})
fb.setupOS2(sTypoAscender=900, sTypoDescender=-200, usWinAscent=900, usWinDescent=200)
fb.setupPost()
fb.save(Path(__file__).parent.parent / "assets/fonts/symbols.ttf")
