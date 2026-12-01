#!/usr/bin/env python3
"""Build the Ryan icon font from the shared forward arrow SVG."""

from pathlib import Path
from xml.etree import ElementTree

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.svgLib.path import parse_path


def main():
    assets = Path(__file__).resolve().parents[1] / "assets"
    svg = ElementTree.parse(assets / "icons/forward-filled.svg")
    path = svg.find("{http://www.w3.org/2000/svg}path").attrib["d"]
    units_per_em = 1200
    scale = units_per_em / 24
    pen = TTGlyphPen(None)
    outline = TransformPen(
        Cu2QuPen(pen, max_err=0.5),
        (scale, 0, 0, -scale, 0, units_per_em),
    )
    parse_path(path, outline)
    arrow = pen.glyph()
    arrow.recalcBounds(None)

    font = FontBuilder(units_per_em, isTTF=True)
    font.setupGlyphOrder([".notdef", "forward"])
    font.setupCharacterMap({0xE900: "forward"})
    font.setupGlyf({".notdef": TTGlyphPen(None).glyph(), "forward": arrow})
    font.setupHorizontalMetrics(
        {".notdef": (units_per_em, 0), "forward": (units_per_em, arrow.xMin)}
    )
    font.setupHorizontalHeader(ascent=units_per_em, descent=0)
    font.setupNameTable({"familyName": "Ryan Icons", "styleName": "Regular"})
    font.setupOS2(sTypoAscender=units_per_em, usWinAscent=units_per_em)
    font.setupPost()
    font.font["head"].created = font.font["head"].modified = 2082844800
    font.font.recalcTimestamp = False
    font.save(assets / "fonts/RyanIcons.ttf")


if __name__ == "__main__":
    main()
