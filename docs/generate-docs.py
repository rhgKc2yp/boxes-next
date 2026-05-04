#!/usr/bin/env python3
"""Run valadoc, then make docs/public/index.html the Boxes landing page."""

from __future__ import annotations

import argparse
import pathlib
import re
import subprocess
import sys


def fix_landing(pub: pathlib.Path) -> None:
    pkg_idx = pub / "index.html"
    if pkg_idx.is_file():
        pkg_idx.rename(pub / "packages.html")

    idx_src = pub / "Boxes" / "index.htm"
    text = idx_src.read_text(encoding="utf-8")
    text = text.replace('href="../style.css"', 'href="style.css"')
    text = text.replace('src="../scripts.js"', 'src="scripts.js"')
    text = text.replace('href="../index.html"', 'href="packages.html"')

    def rewrite_href(m: re.Match[str]) -> str:
        url = m.group(1)
        if url.startswith(("http://", "https://", "/", "#")):
            return m.group(0)
        if url.startswith("Boxes/"):
            return m.group(0)
        if url == "packages.html":
            return m.group(0)
        if url.endswith(".html") or url.endswith(".htm"):
            return f'href="Boxes/{url}"'
        return m.group(0)

    text = re.sub(r'href="([^"]*)"', rewrite_href, text)
    (pub / "index.html").write_text(text, encoding="utf-8")

    needle = 'href="../index.html"'
    fix = 'href="../packages.html"'
    for path in (pub / "Boxes").rglob("*"):
        if path.suffix.lower() not in (".html", ".htm"):
            continue
        if not path.is_file():
            continue
        s = path.read_text(encoding="utf-8")
        if needle not in s:
            continue
        path.write_text(s.replace(needle, fix), encoding="utf-8")


def main() -> None:
    raw = sys.argv[1:]
    if "--" not in raw:
        print(
            "usage: generate-docs.py --stamp STAMP --docs-public DIR -- VALADOC ...",
            file=sys.stderr,
        )
        sys.exit(2)

    sep = raw.index("--")
    pre_argv, valadoc_cmd = raw[:sep], raw[sep + 1:]
    if not valadoc_cmd:
        print("error: missing valadoc invocation after --", file=sys.stderr)
        sys.exit(2)

    p = argparse.ArgumentParser(prog="generate-docs.py", add_help=False)
    p.add_argument("--stamp", required=True)
    p.add_argument("--docs-public", required=True, type=pathlib.Path)
    args = p.parse_args(pre_argv)

    subprocess.run(valadoc_cmd, check=True)
    fix_landing(args.docs_public)
    pathlib.Path(args.stamp).touch()


if __name__ == "__main__":
    main()
