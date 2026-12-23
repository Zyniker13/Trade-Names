#!/usr/bin/env python3
"""Builds the game's word content from the text files in Tools/content.

roots.txt       the real names a shelf may hold: what each one is, and its senses
lookalikes.txt  names that must not share a shelf
tiles.txt       the word tiles: a color pull, and senses

A sense is one idea a word carries ("wet", "old"). Bots reason with senses, and the deal uses them to
give every hand something to work with. People never see them.

Run it from the repository folder: python3 Tools/build-words.py
With --check it writes nothing and fails if the committed content is out of date.
"""
import importlib.util
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
CONTENT = ROOT / "Tools/content"
OUT = ROOT / "Sources/TradeNamesCore/Resources/words.json"
BOOK = ROOT / "Packages/ColorBook/Sources/ColorBook/Resources/ridgway-1912.json"
SENSES = """grows wet old small big sweet noble far night cold hot sharp soft animal sky stone metal cloth
    paper lab war church drink burnt music sick jewel kitchen art work play""".split()
# Color words may not be tiles or appear in a description: they would give half the answer away.
COLOR_WORDS = set("""red orange yellow green blue violet purple pink brown gray black white buff olive drab
    lilac lavender tan crimson scarlet indigo beige maroon colored""".split())


def rows(name, fields):
    for number, line in enumerate((CONTENT / name).read_text(encoding="utf-8").splitlines(), 1):
        if line and not line.startswith("#"):
            parts = line.split("|")
            if fields and len(parts) != fields:
                sys.exit(f"{name}:{number}: expected {fields} fields")
            yield number, parts


def senses(where, text):
    found = text.split()
    for sense in found:
        if sense not in SENSES:
            sys.exit(f"{where}: unknown sense {sense}")
    if not found or len(set(found)) != len(found):
        sys.exit(f"{where}: senses missing or repeated")
    return found


def point_of():
    spec = importlib.util.spec_from_file_location("ridgway", ROOT / "Packages/ColorBook/Tools/build-ridgway.py")
    source = pathlib.Path(spec.origin).read_text(encoding="utf-8").split("\ntext, entries = build()")[0]
    names = {"__file__": spec.origin}
    exec(compile(source, spec.origin, "exec"), names)
    return names["point"]


def build():
    point = point_of()
    in_book = {entry["root"] for entry in json.loads(BOOK.read_text(encoding="utf-8"))["entries"] if "kind" in entry}
    roots, tiles = [], []
    for number, (root, tags, gloss) in rows("roots.txt", 3):
        where = f"roots.txt:{number}"
        if root not in in_book:
            sys.exit(f"{where}: {root} is not in the book")
        clash = COLOR_WORDS & set(re.findall(r"[a-z]+", gloss.lower()))
        if clash:
            sys.exit(f"{where}: the description names a color: {', '.join(clash)}")
        roots.append({"root": root, "senses": senses(where, tags), "gloss": gloss})
    for number, (word, color, tags) in rows("tiles.txt", 3):
        where = f"tiles.txt:{number}"
        if word.lower() in COLOR_WORDS:
            sys.exit(f"{where}: {word} is a color word")
        tile = {"word": word, "senses": senses(where, tags)}
        if color != "-":
            tile["pull"] = point(color)
        tiles.append(tile)
    for label, values in (("root", [r["root"] for r in roots]), ("tile", [t["word"] for t in tiles])):
        repeated = {value for value in values if values.count(value) > 1}
        if repeated:
            sys.exit(f"{label} listed twice: {', '.join(repeated)}")
    known = {root["root"] for root in roots}
    lookalikes = []
    for number, group in rows("lookalikes.txt", None):
        missing = set(group) - known
        if missing or len(group) < 2:
            sys.exit(f"lookalikes.txt:{number}: not dealt: {', '.join(missing)}")
        lookalikes.append(group)
    line = lambda items: ",\n".join("  " + json.dumps(i, ensure_ascii=False, separators=(",", ":")) for i in items)
    return (
        '{\n "roots": [\n' + line(roots) + '\n ],\n "lookalikes": [\n' + line(lookalikes)
        + '\n ],\n "tiles": [\n' + line(tiles) + "\n ]\n}\n"
    ), len(roots), len(tiles), sum("pull" in t for t in tiles)


text, root_count, tile_count, colored = build()
json.loads(text)
if "--check" in sys.argv:
    if OUT.read_text(encoding="utf-8") != text:
        sys.exit("words.json is out of date: run python3 Tools/build-words.py")
    print("words.json is up to date")
else:
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(text, encoding="utf-8")
    print(f"{root_count} names, {tile_count} tiles, {colored} with a color")
