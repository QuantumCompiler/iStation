#!/usr/bin/env python3
"""Validate the docs system, laid out by kind, then platform (lib/documentation/<kind>/<app>/).

Checks, for every application's backlog under DOCS_ROOT (backlog/<app>/, its index README.md):
  - every index row's File link resolves, and every backlog document has a row (both ways);
  - a row's document sits in its table's directory (Version cell: arch. -> architecture/,
    maint. -> maintenance/, a version -> that version's directory), directly under backlog/<app>/
    or under one of its OS folders (macos/, ios/, ipados/) for an item that binds one OS alone;
  - ids are unique within the application's backlog;
  - every Status cell carries one status (🟢 🔒 🚧 ❌), and every 🔒 gate names a pending id
    (in the same backlog, or "<id> (<app>)" / "<app> <id>" for another application's);
  - each ticket whose header carries a field table agrees with its row: the title
    "# <KEY>-<id> · <title>" (the id, and the row's plain title, the Item cell's bold words),
    the Status (emoji and word), the Fix version, **Blocked by** linking exactly the row's
    gates, and **Blocks** linking exactly the rows gated on it (a parenthetical aside is skipped);
  - the backlog overview (backlog/README.md beside the per-application indexes): every row of a
    table with a Status column that links a ticket shows that ticket's index Status, the
    **Being built now:** line links exactly the tickets whose rows are 🚧, and the build order
    (the table with a Step column under "## v<x.y.z>, the release in progress") holds every
    item of that release, at the step its gates give it (1 when it waits on no pending item of
    the release, else one after the latest step it waits on), and nothing else;
and across DOCS_ROOT plus every CLAUDE.md and SKILL.md in the repository: every relative
Markdown link resolves (code spans and fenced blocks are ignored, as are template placeholders).

Usage:
  validate_docs.py DOCS_ROOT [--repo REPO_ROOT] [--ignore SUBSTRING ...]

Exit status 0 when clean, 1 when any error was found. Standard library only.
"""

import argparse
import re
import sys
from pathlib import Path

STATUSES = ("🟢", "🔒", "🚧", "❌")
OS_FOLDERS = {"macos", "ios", "ipados"}
SKIP_DIRS = {".git", "node_modules", "build", "dist", "out", "target", ".venv", "venv",
             "__pycache__", "third_party", "vendor", "_deps", "worktrees", "DerivedData", ".build"}
LINK = re.compile(r"(?<!\!)\[[^\]]*\]\(([^)\s]+)(?:\s+\"[^\"]*\")?\)")
FENCE = re.compile(r"^\s*(```|~~~)")
CODE_SPAN = re.compile(r"(`+)(.+?)\1")
ID = re.compile(r"^[A-Za-z]?\d+[a-z]?$")
GATE_TOKEN = re.compile(r"\b([A-Z]?\d+[a-z]?)\b(?:\s*\(([^)]+)\))?")


def strip_code(lines):
    """Yield (line_number, text) with fenced blocks dropped and code spans blanked."""
    in_fence = False
    for number, line in enumerate(lines, 1):
        if FENCE.match(line):
            in_fence = not in_fence
            continue
        if in_fence:
            continue
        yield number, CODE_SPAN.sub("", line)


def cells(row):
    # A pipe escaped as \| belongs to its cell, as GitHub's tables read it.
    parts = re.split(r"(?<!\\)\|", row.strip().strip("|"))
    return [p.strip() for p in parts]


def clean_id(cell):
    return re.sub(r"[*`~]", "", cell).strip()


def table_dir_for(version):
    v = version.strip().strip("`").lower()
    if v.startswith("arch"):
        return "architecture"
    if v.startswith("maint"):
        return "maintenance"
    return version.strip().strip("`")


def parse_index(readme):
    """Return the index rows: dicts with id, file, version, status, line."""
    rows = []
    header = None
    lines = readme.read_text(encoding="utf-8").splitlines()
    for number, line in enumerate(lines, 1):
        if not line.lstrip().startswith("|"):
            header = None
            continue
        row = cells(line)
        if header is None:
            lowered = [c.lower().strip("* ") for c in row]
            if "#" in lowered and "file" in lowered and "status" in lowered:
                header = {name: lowered.index(name) for name in ("#", "file", "status")}
                for optional in ("version", "item"):
                    if optional in lowered:
                        header[optional] = lowered.index(optional)
            continue
        if set("".join(row)) <= set("-: "):
            continue
        if len(row) <= max(header.values()):
            continue
        link = LINK.search(row[header["file"]])
        rows.append({
            "id": clean_id(row[header["#"]]),
            "file": link.group(1) if link else None,
            "version": row[header["version"]] if "version" in header else None,
            "item": row[header["item"]] if "item" in header else None,
            "status": row[header["status"]],
            "line": number,
        })
    return rows


def check_home(backlog, errors):
    """One application's backlog, backlog/<app>/: its index and its documents."""
    readme = backlog / "README.md"
    rows = parse_index(readme)
    seen = {}
    linked = set()
    for r in rows:
        where = f"{readme}:{r['line']}"
        if not ID.match(r["id"]):
            errors.append(f"{where}: unrecognised id {r['id']!r}")
        if r["id"] in seen:
            errors.append(f"{where}: id {r['id']} repeats line {seen[r['id']]}")
        seen[r["id"]] = r["line"]
        if not r["file"]:
            errors.append(f"{where}: row {r['id']} has no File link")
        else:
            target = (backlog / r["file"].split("#")[0]).resolve()
            linked.add(target)
            if not target.is_file():
                errors.append(f"{where}: row {r['id']} links a missing document {r['file']}")
            if r["version"]:
                expected = table_dir_for(r["version"])
                folders = Path(r["file"].split("#")[0]).parts[:-1]
                placed = (len(folders) == 1 and folders[0] == expected) or (
                    len(folders) == 2 and folders[0] in OS_FOLDERS and folders[1] == expected)
                if expected and not placed:
                    errors.append(f"{where}: row {r['id']} (Version {r['version']}) links into "
                                  f"{'/'.join(folders) or 'the backlog root'}/, expected {expected}/ "
                                  f"or <os>/{expected}/")
        found = [s for s in STATUSES if s in r["status"]]
        if len(found) != 1:
            errors.append(f"{where}: row {r['id']} needs exactly one status of {' '.join(STATUSES)}")
    for doc in backlog.rglob("*.md"):
        if doc.name == "README.md":  # the index, and the OS folders' notes
            continue
        if doc.resolve() not in linked:
            errors.append(f"{doc}: backlog document has no index row")
    return rows


def gate_tokens(status, homes_by_name):
    """The (id, other home or '') gates a 🔒 Status names; "<home> <id>" reads as "<id> (<home>)"."""
    if "🔒" not in status:
        return []
    text = re.sub(r"[*`]", "", status.split("🔒", 1)[1])
    for name in homes_by_name:
        text = re.sub(rf"\b{re.escape(name)}\s+([A-Z]?\d+[a-z]?)\b", rf"\1 ({name})", text, flags=re.I)
    return GATE_TOKEN.findall(text)


def doc_of(readme, r):
    return (readme.parent / r["file"].split("#")[0]).resolve() if r["file"] else None


def gate_docs(home, r, home_rows):
    """The tickets a row's gates name, resolved across every application's backlog."""
    homes_by_name = {h.name.lower(): h for h in home_rows}
    docs = set()
    for gate_id, other in gate_tokens(r["status"], homes_by_name):
        target = homes_by_name.get(other.strip().lower()) if other else home
        if target is None:
            continue  # check_gates reports it
        readme, rows = home_rows[target]
        docs |= {doc_of(readme, x) for x in rows if x["id"] == gate_id and x["file"]}
    return docs


TITLE = re.compile(r"^#\s+([A-Z][A-Z0-9]*)-([A-Za-z]?\d+[a-z]?)\s+·\s+(.+?)\s*$")
FIELD = re.compile(r"^\|\s*\*\*(Status|Fix version|Blocked by|Blocks)\*\*\s*\|(.*)\|\s*$")
STATUS_WORDS = {"🟢": "Ready", "🔒": "Blocked", "🚧": "In progress", "❌": "Cancelled"}


def plain_title(item):
    """The row's plain title: the Item cell's bold words, else the words before its em dash."""
    if not item:
        return None
    bold = re.search(r"\*\*(.+?)\*\*", item)
    text = bold.group(1) if bold else item.split(" — ", 1)[0]
    return text.replace("`", "").strip()


def linked_docs(doc, cell, drop_asides=False):
    """The documents a header cell links, resolved from the ticket's folder."""
    links = []

    def keep(match):
        links.append(match.group(1))
        return f"\0{len(links) - 1}\0"

    text = LINK.sub(keep, cell)
    if drop_asides:
        text = re.sub(r"\([^()]*\)", "", text)  # "(with [6f](…))" is an aside, not a link of the field
    kept = [links[int(i)] for i in re.findall(r"\0(\d+)\0", text)]
    return {(doc.parent / target.split("#")[0]).resolve() for target in kept
            if not re.match(r"^[a-z][a-z0-9+.-]*:", target, re.I) and not target.startswith("#")}


def check_headers(home_rows, errors):
    """A ticket's header restates its row: its key-id title, Status, Fix version, Blocked by, Blocks."""
    blocks = {}  # ticket -> the tickets whose rows are gated on it
    id_of = {}
    for home, (readme, rows) in home_rows.items():
        for r in rows:
            if r["file"]:
                id_of[doc_of(readme, r)] = r["id"]
                for gate in gate_docs(home, r, home_rows):
                    blocks.setdefault(gate, set()).add(doc_of(readme, r))

    def ids(docs):
        return ", ".join(sorted(id_of.get(d, d.name) for d in docs))

    for home, (readme, rows) in home_rows.items():
        for r in rows:
            doc = doc_of(readme, r)
            if not doc or not doc.is_file():
                continue
            lines = doc.read_text(encoding="utf-8").splitlines()
            fields = {}
            for line in lines[:40]:
                m = FIELD.match(line)
                if m and m.group(1) not in fields:
                    fields[m.group(1)] = m.group(2).strip()
            if "Status" not in fields:
                continue  # not a ticket (an older item format): nothing to compare
            row_at = f"({readme}:{r['line']})"
            m = TITLE.match(lines[0]) if lines else None
            title = plain_title(r["item"])
            if not m:
                errors.append(f"{doc}:1: ticket title is not '# <KEY>-{r['id']} · <title>'")
            else:
                if m.group(2) != r["id"]:
                    errors.append(f"{doc}:1: ticket title names {m.group(2)}, its row is {r['id']} {row_at}")
                if title is not None and m.group(3) != title:
                    errors.append(f"{doc}:1: ticket title {m.group(3)!r} differs from its row's {title!r} {row_at}")
            row_status = [s for s in STATUSES if s in r["status"]]
            head_status = [s for s in STATUSES if s in fields["Status"]]
            if row_status and head_status != row_status[:1]:
                errors.append(f"{doc}: header Status {fields['Status']!r} differs from its row's "
                              f"{row_status[0]} {row_at}")
            elif row_status and STATUS_WORDS[row_status[0]] not in fields["Status"]:
                errors.append(f"{doc}: header Status {fields['Status']!r} lacks the word "
                              f"{STATUS_WORDS[row_status[0]]!r}")
            if r["version"] and "Fix version" in fields:
                v = r["version"].strip().strip("`")
                want = {"architecture": "Architecture", "maintenance": "Maintenance"}.get(table_dir_for(v), v)
                if not fields["Fix version"].replace("`", "").startswith(want):
                    errors.append(f"{doc}: header Fix version {fields['Fix version']!r} differs from its row's "
                                  f"Version {r['version']} {row_at}")
            elif r["version"]:
                errors.append(f"{doc}: ticket header has no Fix version field")
            for field, want in (("Blocked by", gate_docs(home, r, home_rows)), ("Blocks", blocks.get(doc, set()))):
                if field not in fields:
                    errors.append(f"{doc}: ticket header has no {field} field")
                    continue
                have = linked_docs(doc, fields[field], drop_asides=(field == "Blocks"))
                if have != want:
                    source = "its row's gates give" if field == "Blocked by" else "the rows gated on it are"
                    errors.append(f"{doc}: header {field} links [{ids(have) or '—'}], {source} "
                                  f"[{ids(want) or '—'}] {row_at}")


def release_steps(version, home_rows):
    """Each pending item of `version`, keyed by its ticket path, with the step its gates give it."""
    items = {}
    for home, (readme, rows) in home_rows.items():
        for r in rows:
            if r["file"] and r["version"] and r["version"].strip().strip("`") == version:
                items[doc_of(readme, r)] = (home, r)
    memo = {}

    def step(doc, seen=()):
        if doc in memo:
            return memo[doc]
        if doc in seen:
            return 1  # a cycle is not this check's to report
        home, r = items[doc]
        waits = [step(g, seen + (doc,)) for g in gate_docs(home, r, home_rows) if g in items]
        memo[doc] = 1 + max(waits) if waits else 1
        return memo[doc]

    return {doc: (step(doc), r) for doc, (_, r) in items.items()}


def check_build_order(overview, lines, home_rows, errors):
    heading = next((m for m in (re.match(r"^##\s+`?(v[\w.\-]+)`?, the release in progress", l) for l in lines) if m), None)
    if not heading:
        return
    expected = release_steps(heading.group(1), home_rows)
    header = None
    found = {}
    table_seen = False
    start = next(i for i, l in enumerate(lines, 1) if l.startswith(heading.group(0)))
    for number, line in strip_code(lines):
        if number <= start:
            continue
        if line.startswith("## "):
            break  # the release's section ends at the next top-level heading
        if not line.lstrip().startswith("|"):
            if table_seen:
                break
            header = None
            continue
        row = cells(line)
        if header is None:
            lowered = [c.lower().strip("* ") for c in row]
            header = lowered.index("step") if "step" in lowered else -1
            table_seen = header >= 0
            continue
        if header < 0 or set("".join(row)) <= set("-: "):
            continue
        link = LINK.search(line)
        if link:
            found[(overview.parent / link.group(1).split("#")[0]).resolve()] = (row[header].strip(), number)
    if not table_seen:
        if expected:
            errors.append(f"{overview}: the release in progress has {len(expected)} item(s) but no "
                          f"build-order table (a Step column)")
        return
    for path, (want, r) in sorted(expected.items()):
        if path not in found:
            errors.append(f"{overview}: the build order lacks {r['id']} ({path.name}), an item of the "
                          f"release in progress")
        elif found[path][0] != str(want):
            errors.append(f"{overview}:{found[path][1]}: the build order puts {r['id']} at step "
                          f"{found[path][0]}, its gates give step {want}")
    for path, (_, number) in found.items():
        if path not in expected:
            errors.append(f"{overview}:{number}: the build order lists {path.name}, which is not a pending "
                          f"item of the release in progress")


def check_overview(overview, home_rows, errors):
    """The overview mirrors the indexes: each linked ticket's Status, Being built now, the build order."""
    status_of = {}
    for readme, rows in home_rows.values():
        for r in rows:
            if r["file"]:
                found = [s for s in STATUSES if s in r["status"]]
                status_of[doc_of(readme, r)] = found[0] if found else None
    building = {doc for doc, s in status_of.items() if s == "🚧"}
    lines = overview.read_text(encoding="utf-8").splitlines()
    header = None
    named_building = None
    named_line = None
    for number, line in strip_code(lines):
        if line.startswith("**Being built now:**"):
            named_building = {(overview.parent / m.group(1).split("#")[0]).resolve() for m in LINK.finditer(line)}
            named_line = number
        if not line.lstrip().startswith("|"):
            header = None
            continue
        row = cells(line)
        if header is None:
            lowered = [c.lower().strip("* ") for c in row]
            header = lowered.index("status") if "status" in lowered else -1
            continue
        if header < 0 or set("".join(row)) <= set("-: ") or len(row) <= header:
            continue
        for match in LINK.finditer(line):
            doc = (overview.parent / match.group(1).split("#")[0]).resolve()
            if doc in status_of:
                shown = [s for s in STATUSES if s in row[header]]
                if shown[:1] != [status_of[doc]]:
                    errors.append(f"{overview}:{number}: shows {row[header] or 'no status'!r} for "
                                  f"{match.group(1)}, whose index row is {status_of[doc]}")
                break
    check_build_order(overview, lines, home_rows, errors)
    if named_building is None:
        if any(home_rows):
            errors.append(f"{overview}: no **Being built now:** line")
        return
    for doc in sorted(building - named_building):
        errors.append(f"{overview}:{named_line}: Being built now does not name {doc.name}, which is 🚧")
    for doc in sorted(named_building - building):
        if doc in status_of:
            errors.append(f"{overview}:{named_line}: Being built now names {doc.name}, which is not 🚧")


def check_gates(home_rows, errors):
    homes_by_name = {home.name.lower(): home for home in home_rows}
    for home, (readme, rows) in home_rows.items():
        pending = {r["id"] for r in rows}
        for r in rows:
            if "🔒" not in r["status"]:
                continue
            tokens = gate_tokens(r["status"], homes_by_name)
            if not tokens:
                errors.append(f"{readme}:{r['line']}: row {r['id']} is 🔒 but names no gate")
            for gate_id, other in tokens:
                target_ids = pending
                if other:
                    other_home = homes_by_name.get(other.strip().lower())
                    if other_home is None:
                        errors.append(f"{readme}:{r['line']}: gate {gate_id} names an unknown home ({other})")
                        continue
                    target_ids = {x["id"] for x in home_rows[other_home][1]}
                if gate_id not in target_ids:
                    errors.append(f"{readme}:{r['line']}: row {r['id']} is gated on {gate_id}, "
                                  f"which is not a pending item")


def markdown_files(docs_root, repo_root):
    files = set(docs_root.rglob("*.md"))
    for name in ("CLAUDE.md", "SKILL.md"):
        for path in repo_root.rglob(name):
            if not any(part in SKIP_DIRS for part in path.relative_to(repo_root).parts):
                files.add(path)
    return sorted(f for f in files if not any(part in SKIP_DIRS for part in f.parts))


def check_links(files, ignores, errors):
    count = 0
    for path in files:
        for number, text in strip_code(path.read_text(encoding="utf-8").splitlines()):
            for match in LINK.finditer(text):
                target = match.group(1).strip("<>")
                if re.match(r"^[a-z][a-z0-9+.-]*:", target, re.I) or target.startswith("#"):
                    continue
                if "{{" in target or any(s in f"{path}:{number}:{target}" for s in ignores):
                    continue
                count += 1
                resolved = (path.parent / target.split("#")[0]).resolve()
                if not resolved.exists():
                    errors.append(f"{path}:{number}: broken link {target}")
    return count


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("docs_root", type=Path)
    parser.add_argument("--repo", type=Path, help="repository root (default: the nearest parent with .git)")
    parser.add_argument("--ignore", action="append", default=[],
                        help="skip links whose 'path:line:target' contains this substring (repeatable)")
    args = parser.parse_args()

    docs_root = args.docs_root.resolve()
    if not docs_root.is_dir():
        sys.exit(f"not a directory: {docs_root}")
    repo_root = args.repo.resolve() if args.repo else next(
        (p for p in [docs_root, *docs_root.parents] if (p / ".git").exists()), docs_root)

    errors = []
    home_rows = {}
    for readme in sorted(docs_root.rglob("backlog/*/README.md")):
        if any(part in SKIP_DIRS for part in readme.parts):
            continue
        backlog = readme.parent
        home_rows[backlog] = (readme, check_home(backlog, errors))
    if not home_rows:
        errors.append(f"{docs_root}: no backlog/<app>/README.md index found")
    check_gates(home_rows, errors)
    check_headers(home_rows, errors)
    # The overview: backlog/README.md, above the per-application indexes.
    for overview in sorted(docs_root.rglob("backlog/README.md")):
        if not any(part in SKIP_DIRS for part in overview.parts):
            check_overview(overview, home_rows, errors)
    files =markdown_files(docs_root, repo_root)
    links = check_links(files, args.ignore, errors)

    for home, (_, rows) in home_rows.items():
        print(f"home {home.relative_to(repo_root) if home.is_relative_to(repo_root) else home}: "
              f"{len(rows)} index rows")
    print(f"links: {links} relative links checked across {len(files)} files")
    if errors:
        print(f"\n{len(errors)} error(s):")
        prefix = f"{repo_root}/"
        for e in errors:
            print(f"  {e.replace(prefix, '')}")
        sys.exit(1)
    print("ALL CLEAN")


if __name__ == "__main__":
    main()
