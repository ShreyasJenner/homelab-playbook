"""Tests for epub-drop-sets.py. Run with: python -m pytest tools"""

import importlib.util
import os
import zipfile
from pathlib import Path

spec = importlib.util.spec_from_file_location("epub_drop_sets", Path(__file__).with_name("epub-drop-sets.py"))
eds = importlib.util.module_from_spec(spec)
spec.loader.exec_module(eds)

# Metadata as Standard Ebooks writes it (A Study in Scarlet, 2026-11).
OPF = """<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="uid">
\t<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
\t\t<dc:title id="title">A Study in Scarlet</dc:title>
\t\t<meta id="collection-1" property="belongs-to-collection">Sherlock Holmes</meta>
\t\t<meta property="collection-type" refines="#collection-1">series</meta>
\t\t<meta property="group-position" refines="#collection-1">1</meta>
\t\t<meta id="collection-2" property="belongs-to-collection">Haycraft-Queen Cornerstones</meta>
\t\t<meta property="collection-type" refines="#collection-2">set</meta>
\t\t<meta id="collection-3" property="belongs-to-collection">Mystery Writers of America Top 100 Mysteries of All Time</meta>
\t\t<meta property="collection-type" refines="#collection-3">set</meta>
\t\t<meta property="group-position" refines="#collection-3">3</meta>
\t\t<meta property="se:subject">Mystery</meta>
\t</metadata>
\t<manifest/>
\t<spine/>
</package>
"""

CONTAINER = """<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
\t<rootfiles><rootfile full-path="epub/content.opf" media-type="application/oebps-package+xml"/></rootfiles>
</container>
"""


def make_epub(path, opf=OPF):
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr(zipfile.ZipInfo("mimetype"), "application/epub+zip", zipfile.ZIP_STORED)
        z.writestr("META-INF/container.xml", CONTAINER)
        z.writestr("epub/content.opf", opf)
        z.writestr("epub/text/chapter-1.xhtml", "<html/>")
    os.chmod(path, 0o664)
    return path


def read_opf(path):
    with zipfile.ZipFile(path) as z:
        return z.read("epub/content.opf").decode()


def test_drops_sets_and_their_refines():
    out, dropped = eds.drop_sets(OPF)
    assert dropped == ["Haycraft-Queen Cornerstones", "Mystery Writers of America Top 100 Mysteries of All Time"]
    assert "collection-2" not in out and "collection-3" not in out
    assert '<meta id="collection-1" property="belongs-to-collection">Sherlock Holmes</meta>' in out
    assert '<meta property="group-position" refines="#collection-1">1</meta>' in out
    assert '<meta property="se:subject">Mystery</meta>' in out
    # Only whole lines go: the rest of the OPF is byte-identical.
    kept = [line for line in OPF.splitlines(keepends=True) if "collection-2" not in line and "collection-3" not in line]
    assert out == "".join(kept)


def test_keeps_untyped_collections_and_attribute_order():
    opf = OPF.replace('<meta id="collection-2" property="belongs-to-collection">',
                      '<meta property="belongs-to-collection" id="collection-2">')
    opf = opf.replace('<meta property="collection-type" refines="#collection-3">set</meta>\n', "")
    out, dropped = eds.drop_sets(opf)
    assert dropped == ["Haycraft-Queen Cornerstones"]
    assert "Mystery Writers of America" in out


def test_rewrites_epub_in_place(tmp_path, capsys):
    p = make_epub(tmp_path / "a-study-in-scarlet.epub")
    assert eds.main([str(tmp_path)]) == 0
    assert "Mystery Writers" not in read_opf(p)
    with zipfile.ZipFile(p) as z:
        first = z.infolist()[0]
        assert (first.filename, first.compress_type) == ("mimetype", zipfile.ZIP_STORED)
        assert [i.filename for i in z.infolist()] == ["mimetype", "META-INF/container.xml",
                                                       "epub/content.opf", "epub/text/chapter-1.xhtml"]
        assert z.testzip() is None
    assert oct(p.stat().st_mode & 0o777) == "0o664"
    assert "dropped 2" in capsys.readouterr().out
    assert not list(tmp_path.glob(".*"))


def test_rerun_leaves_file_alone(tmp_path, capsys):
    p = make_epub(tmp_path / "a.epub")
    eds.main([str(p)])
    before = p.stat().st_mtime_ns
    eds.main([str(p)])
    assert p.stat().st_mtime_ns == before
    assert "unchanged" in capsys.readouterr().out


def test_dry_run_writes_nothing(tmp_path, capsys):
    p = make_epub(tmp_path / "a.epub")
    eds.main(["--dry-run", str(p)])
    assert "Mystery Writers" in read_opf(p)
    assert "would drop 2" in capsys.readouterr().out


def test_warns_about_two_series(tmp_path, capsys):
    opf = OPF.replace("<meta property=\"collection-type\" refines=\"#collection-2\">set</meta>",
                      "<meta property=\"collection-type\" refines=\"#collection-2\">series</meta>")
    p = make_epub(tmp_path / "a.epub", opf)
    eds.main([str(p)])
    assert "2 series collections" in capsys.readouterr().err
