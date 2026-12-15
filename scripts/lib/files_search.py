"""Name and content search. Arguments stay a list; nothing is passed to a shell."""

import json
import os
import re
import stat
import sys
import time
from collections import deque

sys.path.insert(0, os.path.dirname(__file__))
import files_safe as safe  # noqa: E402
import files_size_cache as size_cache  # noqa: E402

CAP = 200
# Name search keeps the best folders and files, not the first hits it walks.
FOLDER_KEEP = 24
FILE_KEEP = 24
DIR_CAP = 100000
SKIP = ("/proc", "/sys", "/dev", "/run")
# Dependency and VCS caches bury a real match. Game libraries stay.
SKIP_DOWN = frozenset({
    "node_modules", ".git", ".hg", ".svn", "__pycache__",
    ".cache", "Cache", "GPUCache", "Code Cache",
    "shadercache", "downloading", "depotcache", "appcache",
})
# Walk these before unrelated trees so a Steam or Wine install is reached
# before the rest of the home directory is listed.
PREFER = frozenset({
    ".local", "share", "steam", "steamapps", "compatdata", "games",
    "pfx", "drive_c", "bottles", "lutris", "wine", "prefixes",
})
# Addon and cache copies of a name should sit below the install folder.
NOISE = frozenset({
    "addons", "interface", "cache", "gpucache", "code cache",
    "shadercache", "node_modules",
})
_WORD = re.compile(r"[^0-9a-z]+")


def fail(reason):
    print(reason, file=sys.stderr)
    raise SystemExit(1)


def emit_line(obj):
    # One object per line, flushed, so the shell can show hits before
    # the rest of the tree has been walked.
    json.dump(obj, sys.stdout, separators=(",", ":"))
    sys.stdout.write("\n")
    sys.stdout.flush()


def flag(argv, name, default=""):
    if name in argv:
        i = argv.index(name)
        if i + 1 >= len(argv):
            fail("usage")
        return argv[i + 1]
    return default


def root_for(scope, folder):
    if scope == "home":
        return safe.home_dir()
    if scope == "computer":
        return "/"
    if scope == "folder":
        path = safe.clean(folder)
        if not safe.can_list(path):
            fail("refused")
        return path
    fail("usage")


def skipped(scope, path):
    if scope != "computer":
        return False
    return path in SKIP or any(path.startswith(item + "/") for item in SKIP)


def words_of(text):
    return [part for part in _WORD.split(text.casefold()) if part]


def acronym_hit(words, token):
    # "wow" is the initials of "World of Warcraft", including the short "of".
    count = len(words)
    for start in range(count):
        acc = ""
        for index in range(start, count):
            acc += words[index][:1]
            if acc == token:
                return True
            if len(acc) >= len(token):
                break
    return False


def token_score(token, folded, words):
    if any(word == token for word in words):
        return 80
    if len(token) < 2:
        return 0
    if any(word.startswith(token) for word in words):
        return 55
    if acronym_hit(words, token):
        return 70
    if token in folded:
        return 15
    return 0


def bare(text):
    return _WORD.sub("", text.casefold())


def score_name(name, query):
    # Every word of the query has to match. One shared substring is not enough:
    # "wow forever game" must not be a pile of unrelated "game" files.
    # "_forever_" is the same name as "Forever" once the separators are gone.
    folded_query = query.casefold().strip()
    tokens = words_of(folded_query)
    if not tokens:
        return 0
    folded = name.casefold()
    if folded == folded_query or (bare(name) and bare(name) == bare(folded_query)):
        return 1000
    words = words_of(name)
    total = 400 if folded.startswith(folded_query) else 0
    for token in tokens:
        hit = token_score(token, folded, words)
        if hit <= 0:
            return 0
        total += hit
    return total


def buried(path):
    parts = [part.casefold() for part in path.split("/")[:-1] if part]
    return any(part in NOISE for part in parts)


def created_of(st):
    birth = getattr(st, "st_birthtime", None)
    try:
        if birth:
            return int(birth)
    except (TypeError, ValueError):
        pass
    return int(st.st_ctime)


def hit_row(path, name, is_dir, st, score, line=""):
    # Same stamps the folder list paints. Folder totals reuse a saved
    # measure when one exists; a cold hit stays at -1 so the walk stays
    # short.
    if is_dir:
        size = size_cache.read(path, st.st_mtime_ns)
        if size is None:
            size = -1
    else:
        size = int(st.st_size)
    kind = "dir" if is_dir else (os.path.splitext(name)[1].lower().lstrip(".") or "file")
    return {
        "path": path,
        "name": name,
        "dir": is_dir,
        "score": score,
        "line": line,
        "size": size,
        "mtime": int(st.st_mtime),
        "created": created_of(st),
        "kind": kind,
        "readable": True,
        "link": False,
    }


def search_roots(scope, folder):
    if scope == "computer":
        return ["/"]
    if scope == "home":
        return [safe.home_dir()]
    return [root_for("folder", folder)]


def regex_of(query):
    """/pattern/ or re:pattern is a regular expression (case ignored);
    anything else is words. A bad pattern is refused, not searched."""
    text = query.strip()
    if len(text) > 2 and text.startswith("/") and text.endswith("/"):
        body = text[1:-1]
    elif text.casefold().startswith("re:") and len(text) > 3:
        body = text[3:]
    else:
        return None
    try:
        return re.compile(body, re.IGNORECASE)
    except (re.error, OverflowError, RecursionError):
        fail("regex")


def matcher(query):
    rx = regex_of(query)
    if rx is None:
        return lambda name: score_name(name, query)

    def by_regex(name):
        hit = rx.search(name)
        if hit is None:
            return 0
        if hit.group(0) == name:
            return 1000
        return 400 if hit.start() == 0 else 200
    return by_regex


def inside(path, root):
    return root == "/" or path == root or path.startswith(root.rstrip("/") + "/")


# Where a hit sits says how close it is to what the user is looking at:
# the open folder first, then what lies under it, then the rest.
HERE_BONUS = 600
UNDER_BONUS = 300
# Folders walked under the open one before the wider search begins.
NEAR_CAP = 20000


def cmd_names(scope, folder, query, hidden, near=""):
    # Three rounds, each painted as soon as it is done: the open folder
    # (instant), the folders under it, then the whole search area. The
    # best folders and files are kept for the whole walk. A hidden parent
    # such as .local is entered so a Steam install can be found, and a
    # matching install directory is listed before unrelated trees.
    show_hidden = hidden == "1"
    score_of = matcher(query)
    folders = {}
    files = {}
    seen = set()
    dir_visits = 0
    last = 0.0
    roots = search_roots(scope, folder)
    try:
        near_path = safe.clean(near) if near else ""
    except safe.Refuse:
        near_path = ""
    if near_path and not (os.path.isdir(near_path) and any(inside(near_path, r) for r in roots)):
        near_path = ""

    def publish(force=False):
        nonlocal last
        now = time.monotonic()
        if not force and last and now - last < 0.15:
            return
        last = now
        rows = [item for _score, item in folders.values()]
        rows.extend(item for _score, item in files.values())
        rows.sort(key=lambda row: (-row["score"], row["name"].casefold()))
        emit_line({"q": query, "replace": rows})

    def consider(pool, limit, score, path, name, is_dir, depth):
        score -= min(depth, 40)
        if is_dir:
            score += 25
        if buried(path):
            score -= 450
        if near_path:
            if os.path.dirname(path) == near_path:
                score += HERE_BONUS
            elif inside(path, near_path):
                score += UNDER_BONUS
        if score <= 0:
            return
        prev = pool.get(path)
        if prev is not None and prev[0] >= score:
            return
        if len(pool) >= limit and min(v[0] for v in pool.values()) >= score:
            return
        if not os.access(path, os.R_OK):
            return
        try:
            st = os.lstat(path)
        except OSError:
            return
        pool[path] = (score, hit_row(path, name, is_dir, st, score))
        if len(pool) > limit:
            del pool[min(pool, key=lambda key: pool[key][0])]
        publish()

    def scan(current, depth, queue):
        # The type comes from the directory listing itself: only a hit
        # costs a stat, so a large tree walks quickly.
        try:
            listing = os.scandir(current)
        except OSError:
            return
        with listing:
            for item in listing:
                path = item.path
                if skipped(scope, path):
                    continue
                try:
                    is_dir = item.is_dir(follow_symlinks=False)
                except OSError:
                    continue
                down = is_dir and item.name not in SKIP_DOWN
                if item.name.startswith(".") and not show_hidden:
                    if down:
                        queue.append((path, depth + 1))
                    continue
                got = score_of(item.name)
                if got > 0:
                    pool = folders if is_dir else files
                    consider(pool, FOLDER_KEEP if is_dir else FILE_KEEP, got, path, item.name, is_dir, depth)
                if down:
                    low = item.name.casefold()
                    if low in PREFER or got > 0:
                        queue.appendleft((path, depth + 1))
                    else:
                        queue.append((path, depth + 1))

    def walk(queue, cap):
        nonlocal dir_visits
        while queue and dir_visits < cap:
            current, depth = queue.popleft()
            if current in seen or skipped(scope, current):
                continue
            seen.add(current)
            dir_visits += 1
            scan(current, depth, queue)

    queue = deque()
    if near_path:
        seen.add(near_path)
        dir_visits += 1
        scan(near_path, 0, queue)
        publish(True)
        walk(queue, NEAR_CAP)
        publish(True)
    for root in roots:
        queue.append((root, 0))
    walk(queue, DIR_CAP)
    # The last paint can afford the folder totals. Earlier replaces stay
    # light so hits appear while the tree is still walking.
    for path, (score, row) in list(folders.items()):
        if int(row.get("size", -1)) >= 0:
            continue
        try:
            st = os.lstat(path)
        except OSError:
            continue
        filled = dict(row)
        filled["size"] = size_cache.total(path, st)
        folders[path] = (score, filled)
    publish(True)


# Content search reads text files itself, so it walks in the same order as
# the name search and stops at once; big and binary files are skipped.
TEXT_CAP = 16 * 1024 * 1024
BINARY_PEEK = 8192


def text_hit(path, rx):
    try:
        with open(path, "rb") as fh:
            head = fh.read(BINARY_PEEK)
            if b"\0" in head:
                return None
            data = head + fh.read(TEXT_CAP)
    except OSError:
        return None
    text = data.decode("utf-8", "replace")
    found = rx.search(text)
    if found is None:
        return None
    begin = text.rfind("\n", 0, found.start()) + 1
    stop = text.find("\n", found.end())
    line = text[begin:stop if stop >= 0 else len(text)].strip()
    return text.count("\n", 0, found.start()) + 1, line[:200]


def cmd_contents(scope, folder, query, hidden, near=""):
    rx = regex_of(query) or re.compile(re.escape(query.strip()), re.IGNORECASE)
    show_hidden = hidden == "1"
    roots = search_roots(scope, folder)
    try:
        near_path = safe.clean(near) if near else ""
    except safe.Refuse:
        near_path = ""
    if near_path and not (os.path.isdir(near_path) and any(inside(near_path, r) for r in roots)):
        near_path = ""
    seen = set()
    found = 0
    visits = 0

    def scan(current, depth, queue):
        nonlocal found
        try:
            listing = os.scandir(current)
        except OSError:
            return
        with listing:
            items = sorted(listing, key=lambda item: item.name.casefold())
        for item in items:
            if found >= CAP:
                return
            if skipped(scope, item.path) or (item.name.startswith(".") and not show_hidden):
                continue
            try:
                if item.is_dir(follow_symlinks=False):
                    if item.name not in SKIP_DOWN:
                        queue.append((item.path, depth + 1))
                    continue
                if not item.is_file(follow_symlinks=False):
                    continue
                st = item.stat(follow_symlinks=False)
            except OSError:
                continue
            if st.st_size > TEXT_CAP or not os.access(item.path, os.R_OK):
                continue
            hit = text_hit(item.path, rx)
            if hit is None:
                continue
            score = 100 - min(depth, 40)
            if near_path and os.path.dirname(item.path) == near_path:
                score += HERE_BONUS
            elif near_path and inside(item.path, near_path):
                score += UNDER_BONUS
            row = hit_row(item.path, item.name, False, st, score, str(hit[0]))
            row["text"] = hit[1]
            row["q"] = query
            emit_line(row)
            found += 1

    def walk(queue, cap):
        nonlocal visits
        while queue and visits < cap and found < CAP:
            current, depth = queue.popleft()
            if current in seen or skipped(scope, current):
                continue
            seen.add(current)
            visits += 1
            scan(current, depth, queue)

    queue = deque()
    if near_path:
        seen.add(near_path)
        visits += 1
        scan(near_path, 0, queue)
        walk(queue, NEAR_CAP)
    for root in roots:
        queue.append((root, 0))
    walk(queue, DIR_CAP)


def main(argv):
    if len(argv) < 2 or argv[1] not in ("names", "contents"):
        fail("usage")
    scope = flag(argv, "--scope", "folder")
    folder = flag(argv, "--root", "")
    query = flag(argv, "--query", "")
    hidden = flag(argv, "--hidden", "0")
    near = flag(argv, "--near", "")
    if not query or "\0" in query:
        return
    try:
        if argv[1] == "names":
            cmd_names(scope, folder, query, hidden, near)
        else:
            cmd_contents(scope, folder, query, hidden, near)
    except safe.Refuse as exc:
        fail(exc.reason)


if __name__ == "__main__":
    main(sys.argv)
