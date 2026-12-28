#!/usr/bin/env python3
"""Build OpenXMBUI Sans from the variable font of M PLUS 1. See README.md."""

import sys
from unicodedata import normalize

from fontTools.subset import Options, Subsetter
from fontTools.ttLib import TTFont
from fontTools.ttLib.scaleUpem import scale_upem
from fontTools.varLib.instancer import instantiateVariableFont

NAME = "OpenXMBUI Sans"
WEIGHT = 490
SCALE = 1.063
# Space added at the left and the right of characters, in thousandths of an em
SPACING = {
    "aceosGOQS": (14, -10),
    "dgqy": (10, -30),
    "bhknpuDPE": (-4, -10),
    "mwUK": (-18, -28),
    "t": (-35, -110),
    "f": (-45, -90),
    "T": (-33, -58),
    "/": (-42, -77),
    "r": (-8, -70),
    "CL": (-5, -28),
    "1": (-22, 34),
    "2": (16, -4),
    "3": (25, -13),
    "0456789": (3, 9),
    " ": (0, 41),
    "™": (0, -30),
}
OTHER_LETTERS = (-8, -26)
# Left and right edge of the stem, and the scale of the arms next to it. Full arms
# would touch the neighbours.
SHORTER_ARMS = {"t": (148, 261, 0.62), "f": (172, 285, 0.75)}
ASCENT, DESCENT, LINE_GAP = 780, -193, 62
CHARACTERS = [
    *range(0x20, 0x7F), *range(0xA0, 0x180), *range(0x2010, 0x2016), *range(0x2018, 0x201F),
    0x2020, 0x2021, 0x2022, 0x2026, 0x2030, 0x2039, 0x203A, 0x2044, 0x20AC, 0x2116, 0x2122,
    0x2212,
]


def spacing(character: str) -> tuple[int, int]:
    base = normalize("NFD", character)[0]
    for characters, value in SPACING.items():
        if base in characters:
            return value
    return OTHER_LETTERS if base.isalpha() else (0, 0)


def main(source: str, target: str) -> None:
    font = TTFont(source, recalcTimestamp=False)
    instantiateVariableFont(font, {"wght": WEIGHT}, inplace=True)

    options = Options(layout_features=[], hinting=False, notdef_outline=True, name_IDs=[0, 1, 2, 3, 4, 5, 6, 13, 14])
    options.drop_tables += ["BASE", "GDEF", "GPOS", "GSUB", "STAT", "vhea", "vmtx"]
    subsetter = Subsetter(options)
    subsetter.populate(unicodes=CHARACTERS)
    subsetter.subset(font)

    units = font["head"].unitsPerEm
    scale_upem(font, round(units * SCALE))
    font["head"].unitsPerEm = units

    names = {name: chr(code) for code, name in font.getBestCmap().items()}
    metrics = font["hmtx"].metrics
    for name, character in names.items():
        advance, bearing = metrics[name]
        left, right = spacing(character)
        metrics[name] = (advance + left + right, bearing + left)

    for character, (left, right, scale) in SHORTER_ARMS.items():
        name = font.getBestCmap()[ord(character)]
        glyph = font["glyf"][name]
        for index, (x, y) in enumerate(glyph.coordinates):
            stem = min(max(x, left), right)
            glyph.coordinates[index] = (round(stem + (x - stem) * scale), y)
        advance, bearing = metrics[name]
        old_left = glyph.xMin
        glyph.recalcBounds(font["glyf"])
        metrics[name] = (advance, bearing + glyph.xMin - old_left)

    hhea, os2 = font["hhea"], font["OS/2"]
    hhea.ascent = os2.sTypoAscender = ASCENT
    hhea.descent = os2.sTypoDescender = DESCENT
    hhea.lineGap = os2.sTypoLineGap = LINE_GAP
    os2.usWeightClass = 500

    postscript = NAME.replace(" ", "")
    version = str(font["name"].getName(5, 3, 1))
    for name_id, value in {1: NAME, 2: "Regular", 3: f"{postscript};{version}", 4: NAME, 6: postscript}.items():
        font["name"].setName(value, name_id, 3, 1, 0x409)
    font.save(target)


main(*sys.argv[1:3])
