#!/usr/bin/env python3
# FB Changed (20261230): added this shared Markdown check module. The README
# checks (tool/tests/test_readme.py), the docs table check
# (tool/tests/test_docs_markdown.py) and the GitHub Pages publish check
# (tool/update_github_pages.py) use these functions now, so the rules stay in
# one place. The checks use only the Python standard library.
# FB Changed (20261230): added scan_markdown as the one HTML comment and code
# fence state machine. The docs table check and the README split check both
# call it now, instead of keeping two copies of the line state loop.

"""Shared Markdown scanners for README, docs and GitHub Pages checks."""

from __future__ import annotations

import re

# FB Changed (20261230): moved these patterns here from tool/tests/test_readme.py.
LIST_RE = re.compile(r"^( *)([-*+]|\d+[.)])( +)(?=\S|$)")
BLOCK_RE = re.compile(r"^\s*(?:#{1,6}\s|```|~~~|\||>|(?:[-*_]\s*){3,}$)")


def strip_inline_code(line: str) -> str:
    """Return the line with inline code spans replaced by spaces.

    FB Changed (20261230): added this helper so a backtick span that shows
    Markdown, for example `<!-- note`, is not read as a real HTML comment.
    The spaces keep the line length, so column checks stay correct.
    """
    chars = list(line)
    index = 0
    length = len(line)
    while index < length:
        if line[index] != "`":
            index += 1
            continue
        run_end = index
        while run_end < length and line[run_end] == "`":
            run_end += 1
        ticks = "`" * (run_end - index)
        close = line.find(ticks, run_end)
        if close == -1:
            index = run_end
            continue
        for pos in range(index, close + len(ticks)):
            chars[pos] = " "
        index = close + len(ticks)
    return "".join(chars)


def scan_markdown(text: str) -> tuple[list[str], list[bool], int]:
    """Scan Markdown with one shared HTML comment and code fence state machine.

    FB Changed (20261230): added this shared scanner. The docs table check
    and the README split check call it now, so the comment and fence rules
    live in one place. Inline code spans are ignored.
    Returns (kinds, ends_with_comment, unclosed_comment):
    - kinds[i] is "c" for a line-start HTML comment line, "f" for a fenced
      code line, or "" for another line.
    - ends_with_comment[i] is True when line i ends with an HTML comment close.
    - unclosed_comment is the 1-based start line of an unclosed line-start
      HTML comment, or 0.
    """
    lines = text.splitlines()
    kinds: list[str] = [""] * len(lines)
    ends_with_comment = [False] * len(lines)
    fence = ""
    in_comment = False
    comment_is_line = False
    comment_start = 0
    for index, line in enumerate(lines):
        stripped = line.strip()
        if fence:
            kinds[index] = "f"
            if stripped.startswith(fence):
                fence = ""
            continue
        if not in_comment and stripped.startswith(("```", "~~~")):
            kinds[index] = "f"
            fence = stripped[:3]
            continue
        if in_comment and comment_is_line:
            kinds[index] = "c"
        rest = strip_inline_code(line)
        indent = len(line) - len(line.lstrip())
        line_comment = line.startswith("<!--", indent)
        if not in_comment and line_comment:
            kinds[index] = "c"
        ends_comment = False
        # FB Changed (20261230): mask inline code only outside HTML comments.
        # Inside an open comment, backticks do not hide a real --> close. The
        # old loop is kept, commented, for history.
        # while rest:
        #     if in_comment:
        #         end = rest.find("-->")
        #         if end == -1:
        #             break
        #         in_comment = False
        #         comment_is_line = False
        #         rest = rest[end + 3:]
        #     else:
        #         start = rest.find("<!--")
        #         if start == -1:
        #             break
        #         after = rest[start + 4:]
        #         end = after.find("-->")
        #         if end == -1:
        #             in_comment = True
        #             comment_start = index + 1
        #             comment_is_line = line_comment and start == indent
        #             break
        #         rest = after[end + 3:]
        #         if line_comment and start == indent:
        #             kinds[index] = "c"
        #     if not rest.strip():
        #         ends_comment = True
        #         break
        pos = 0
        while pos < len(line):
            if in_comment:
                end = line.find("-->", pos)
                if end == -1:
                    break
                in_comment = False
                comment_is_line = False
                pos = end + 3
            else:
                start = rest.find("<!--", pos)
                if start == -1:
                    break
                end = line.find("-->", start + 4)
                if end == -1:
                    in_comment = True
                    comment_start = index + 1
                    comment_is_line = line_comment and start == indent
                    break
                pos = end + 3
                if line_comment and start == indent:
                    kinds[index] = "c"
            if not line[pos:].strip():
                ends_comment = True
                break
        ends_with_comment[index] = ends_comment
    unclosed = comment_start if in_comment and comment_is_line else 0
    return kinds, ends_with_comment, unclosed


def comment_before_table_lines(text: str) -> list[int]:
    """Return line numbers where an HTML comment close sits before a table row.

    FB Changed (20261230): moved this helper here from
    tool/tests/test_docs_markdown.py and added inline code handling. It skips
    fenced code blocks and only counts a --> that closes a real HTML comment.
    A kramdown table needs a blank line before it, so a comment directly before
    a table row makes the table show as plain text on the GitHub Pages site.
    """
    # FB Changed (20261230): use the shared Markdown state machine. The old
    # scanner lines are kept, commented, for history.
    # lines = text.splitlines()
    # hits: list[int] = []
    # in_fence = ""
    # in_comment = False
    # for index, line in enumerate(lines):
    #     stripped = line.strip()
    #     if in_fence:
    #         if stripped.startswith(in_fence):
    #             in_fence = ""
    #         continue
    #     if not in_comment and stripped.startswith(("```", "~~~")):
    #         in_fence = stripped[:3]
    #         continue
    #     rest = strip_inline_code(line)
    #     ends_with_comment = False
    #     while rest:
    #         if in_comment:
    #             end = rest.find("-->")
    #             if end == -1:
    #                 break
    #             in_comment = False
    #             rest = rest[end + 3:]
    #         else:
    #             start = rest.find("<!--")
    #             if start == -1:
    #                 break
    #             after = rest[start + 4:]
    #             end = after.find("-->")
    #             if end == -1:
    #                 in_comment = True
    #                 break
    #             rest = after[end + 3:]
    #         if not rest.strip():
    #             ends_with_comment = True
    #             break
    #     if (
    #         ends_with_comment
    #         and index + 1 < len(lines)
    #         and lines[index + 1].lstrip().startswith("|")
    #     ):
    #         hits.append(index + 1)
    # return hits
    lines = text.splitlines()
    _kinds, ends_with_comment, _unclosed = scan_markdown(text)
    return [
        index + 1
        for index in range(len(lines) - 1)
        if ends_with_comment[index]
        and lines[index + 1].lstrip().startswith("|")
    ]


def comment_split_lines(text: str) -> list[int]:
    """Return comment start line numbers that split a Markdown list or paragraph.

    FB Changed (20261230): moved this helper here from
    tool/tests/test_readme.py. It marks HTML comment and fenced code lines,
    then tests the lines beside each comment run for a split list or paragraph.
    """
    # FB Changed (20261230): use the shared Markdown state machine. The old
    # line state loop is kept, commented, for history.
    # lines = text.splitlines()
    # kind = [""] * len(lines)
    # fence = open_comment = 0
    # for i, item in enumerate(lines):
    #     s = item.strip()
    #     if open_comment:
    #         kind[i], open_comment = "c", 0 if "-->" in item else open_comment
    #     elif fence:
    #         kind[i], fence = "f", 0 if s.startswith(fence) else fence
    #     elif s.startswith(("```", "~~~")):
    #         kind[i], fence = "f", s[:3]
    #     elif item.lstrip().startswith("<!--"):
    #         kind[i], open_comment = "c", 0 if "-->" in item else i + 1
    # if open_comment:
    #     raise AssertionError(
    #         "README.md has an unclosed HTML comment at line %d." % open_comment
    #     )
    lines = text.splitlines()
    kind, _ends_with_comment, open_comment = scan_markdown(text)
    if open_comment:
        raise AssertionError(
            "README.md has an unclosed HTML comment at line %d." % open_comment
        )

    def mark(item):
        m = LIST_RE.match(item)
        return m and (
            len(m[1]),
            m.end(2) + len(m[3]),
            m[2] if m[2] in "-*+" else m[2][-1],
        )

    splits: list[int] = []
    i = 0
    while i < len(lines):
        if kind[i] != "c":
            i += 1
            continue
        start = i
        while i < len(lines) and kind[i] == "c":
            i += 1
        end = i - 1
        indent = min(
            (
                len(l) - len(l.lstrip())
                for l in lines[start:end + 1]
                if l.strip()[:4] == "<!--"
            ),
            default=0,
        )
        p, code = start - 1, False
        while p >= 0 and (kind[p] or not lines[p].strip()):
            code = code or kind[p] == "f"
            p -= 1
        n = end + 1
        while n < len(lines) and (kind[n] == "c" or not lines[n].strip()):
            n += 1
        if indent > 3 or p < 0 or n >= len(lines):
            continue
        prev, nxt = lines[p], lines[n]
        pm, nm = mark(prev), mark(nxt)
        pi, ni = len(prev) - len(prev.lstrip()), len(nxt) - len(nxt.lstrip())
        is_fence = nxt.strip().startswith(("```", "~~~"))
        adj = bool(
            0 < start
            and end + 1 < len(lines)
            and lines[start - 1].strip()
            and lines[end + 1].strip()
        )
        split = False
        if pm and indent < pm[1]:
            split = bool(nm and (nm[0], nm[2]) == (pm[0], pm[2])) or (
                is_fence and ni >= pm[1]
            )
            split = split or (
                not nm
                and not is_fence
                and not BLOCK_RE.match(nxt)
                and ni >= pm[1]
            )
            split = split or bool(
                adj
                and not BLOCK_RE.match(lines[end + 1])
                and not mark(lines[end + 1])
            )
        elif pi > 0 and indent < pi and not BLOCK_RE.match(prev):
            split = bool(nm and (pi >= nm[1] or code)) or bool(
                not nm and is_fence and ni >= pi
            )
            split = split or (
                not nm
                and not is_fence
                and not BLOCK_RE.match(nxt)
                and ni >= pi
            )
        if adj and not BLOCK_RE.match(prev) and not BLOCK_RE.match(nxt):
            a, b = lines[start - 1], lines[end + 1]
            split = split or (
                not mark(a)
                and not mark(b)
                and not a.startswith(" ")
                and not b.startswith(" ")
            )
        if split:
            splits.append(start + 1)
    return splits
