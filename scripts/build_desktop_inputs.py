"""Work out what scripts/build_desktop.sh compiles, from the repo root.

graph OUT     write .dart_tool/package_graph.json to OUT with the app depending
              only on the packages that ship assets (so on no web plugin)
imports FILE  print a Dart file that imports every package library which FILE
              and the app files it reaches import in a web build
"""

import json
import re
import sys
from pathlib import Path
from urllib.parse import unquote, urlparse

APP = "todo"
ASSETS = re.compile(r"^  (assets|fonts|shaders):", re.MULTILINE)
# An import or export up to its semicolon, with any conditional URIs in it.
DIRECTIVE = re.compile(r"^(?:import|export)\s+(['\"])(.+?)\1([^;]*);", re.MULTILINE)
BRANCH = re.compile(r"if\s*\(\s*([\w.]+)[^)]*\)\s*(['\"])(.+?)\2")
WEB_LIBRARIES = {f"dart.library.{n}" for n in ("js_interop", "js_util", "js", "html")}


def trimmed_graph() -> str:
    """Return the package graph with the app's dependencies cut down."""
    graph = json.loads(Path(".dart_tool/package_graph.json").read_text())
    config = json.loads(Path(".dart_tool/package_config.json").read_text())
    roots = {p["name"]: Path(unquote(urlparse(p["rootUri"]).path)) for p in config["packages"]}
    packages = {p["name"]: p for p in graph["packages"]}
    seen: set[str] = set()
    queue = list(packages[APP]["dependencies"])
    while queue:
        name = queue.pop()
        if name not in seen:
            seen.add(name)
            queue += packages[name]["dependencies"]
    with_assets = {n for n in seen if ASSETS.search((roots[n] / "pubspec.yaml").read_text())}
    packages[APP]["dependencies"] = sorted(with_assets | {"flutter"})
    packages[APP]["devDependencies"] = []
    return json.dumps(graph)


def package_imports(entries: list[str]) -> str:
    """Return a Dart file importing the package libraries the entries reach."""
    seen: set[Path] = set()
    found: set[str] = set()
    queue = [Path(entry).resolve() for entry in entries]
    while queue:
        path = queue.pop()
        if path in seen:
            continue
        seen.add(path)
        for _, default, rest in DIRECTIVE.findall(path.read_text()):
            web = (uri for name, _, uri in BRANCH.findall(rest) if name in WEB_LIBRARIES)
            uri = next(web, default)
            if uri.startswith(f"package:{APP}/"):
                queue.append(Path("lib", uri.split("/", 1)[1]).resolve())
            elif uri.startswith("package:"):
                found.add(uri)
            elif not uri.startswith("dart:"):
                queue.append((path.parent / uri).resolve())
    return "\n".join([*(f"import '{uri}';" for uri in sorted(found)), "", "void main() {}"])


if __name__ == "__main__":
    if sys.argv[1] == "graph":
        Path(sys.argv[2]).write_text(trimmed_graph())
    else:
        print(package_imports(sys.argv[2:]))
