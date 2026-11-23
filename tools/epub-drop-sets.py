#!/usr/bin/env python3
"""Drop an EPUB's "set" collections, so Kavita files it under its real series.

Usage: epub-drop-sets <epub or folder>... [--dry-run]

Standard Ebooks tags a book with its series and with every reading list it is
on, all as EPUB 3 belongs-to-collection: "Sherlock Holmes" (collection-type
series) and "Mystery Writers of America Top 100 Mysteries of All Time" (set).
Kavita ignores collection-type and takes the last collection as the series and
the last group-position as the volume, so books end up under a reading list's
name, and books that share a list position collapse into one. This removes
each collection typed "set" and the metas that refine it, rewriting the EPUB
in place. Collections typed "series" or not typed at all are kept. Folders are
searched for *.epub. See docs/services/kavita.md.

Standard library only, so it runs without a venv.
"""

import argparse
import html
import os
import re
import shutil
import sys
import zipfile
from pathlib import Path

META = re.compile(r'[ \t]*<meta\b[^>]*?(?:/>|>[^<]*</meta>)[ \t]*(?:\r?\n)?')


def attr(tag, name):
    m = re.search(r'\b%s\s*=\s*["\']([^"\']*)["\']' % re.escape(name), tag)
    return m.group(1) if m else None


def text(tag):
    m = re.search(r'>([^<]*)</meta>', tag)
    return html.unescape(m.group(1)).strip() if m else ""


def collections(opf):
    """[(id, name, type)] for each belongs-to-collection, in OPF order."""
    metas = [m.group(0) for m in META.finditer(opf)]
    types = {attr(t, "refines").lstrip("#"): text(t) for t in metas
             if attr(t, "property") == "collection-type" and attr(t, "refines")}
    return [(attr(t, "id"), text(t), types.get(attr(t, "id"))) for t in metas
            if attr(t, "property") == "belongs-to-collection"]


def drop_sets(opf):
    """Return the OPF without its "set" collections, and their names.
    Only the dropped elements change; each goes with its own line."""
    cols = collections(opf)
    sets = {i for i, _, kind in cols if kind == "set" and i}

    def keep(m):
        t = m.group(0)
        if attr(t, "property") == "belongs-to-collection" and attr(t, "id") in sets:
            return ""
        if (attr(t, "refines") or "").lstrip("#") in sets:
            return ""
        return t

    return META.sub(keep, opf), [name for i, name, _ in cols if i in sets]


def opf_path(z):
    container = z.read("META-INF/container.xml").decode("utf-8")
    m = re.search(r'full-path\s*=\s*["\']([^"\']+)["\']', container)
    if not m:
        raise ValueError("no rootfile in META-INF/container.xml")
    return m.group(1)


def process(path, dry_run=False):
    with zipfile.ZipFile(path) as z:
        name = opf_path(z)
        opf = z.read(name).decode("utf-8")
        new, dropped = drop_sets(opf)
        series = [n for _, n, kind in collections(new) if kind != "set"]
        if len(series) > 1:
            print(f"warning: {path}: {len(series)} series collections left ({', '.join(series)}); "
                  "Kavita takes the last", file=sys.stderr)
        if not dropped:
            print(f"unchanged      {path}")
            return
        if dry_run:
            print(f"would drop {len(dropped)}: {'; '.join(dropped)}  {path}")
            return
        tmp = path.with_name(f".{path.name}.tmp")
        try:
            with zipfile.ZipFile(tmp, "w") as out:
                for info in z.infolist():
                    data = new.encode("utf-8") if info.filename == name else z.read(info)
                    out.writestr(info, data)
            shutil.copymode(path, tmp)
            os.replace(tmp, path)
        finally:
            tmp.unlink(missing_ok=True)
    print(f"dropped {len(dropped)}: {'; '.join(dropped)}  {path}")


def epubs(args):
    for a in map(Path, args):
        if a.is_dir():
            yield from sorted(a.rglob("*.epub"))
        else:
            yield a


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("paths", nargs="+", help="EPUB files or folders to search for them")
    ap.add_argument("--dry-run", action="store_true", help="say what would be dropped, change nothing")
    args = ap.parse_args(argv)
    status = 0
    for p in epubs(args.paths):
        try:
            process(p, args.dry_run)
        except (OSError, KeyError, ValueError, UnicodeDecodeError, zipfile.BadZipFile) as e:
            print(f"error: {p}: {e}", file=sys.stderr)
            status = 1
    return status


if __name__ == "__main__":
    sys.exit(main())
