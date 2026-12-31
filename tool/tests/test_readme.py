# FB Changed (20261226): added this test file. It checks that README.md hides
# old history notes in HTML comments and keeps active code blocks runnable.

from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
README = ROOT / "README.md"
PUBSPEC = ROOT / "pubspec.yaml"
# FB Changed (20261230): import the shared Markdown scanner from tool/.
TOOL_DIR = Path(__file__).resolve().parents[1]
if str(TOOL_DIR) not in sys.path:
    sys.path.insert(0, str(TOOL_DIR))

# FB Changed (20261230): README and docs checks use one shared scanner now.
import markdown_checks as _markdown_checks  # noqa: E402


def _readme_text() -> str:
    return README.read_text(encoding="utf-8")


def _strip_html_comments(text: str) -> str:
    return re.sub(r"<!--[\s\S]*?-->", "", text)


def _active_code_blocks(text: str):
    lines = text.splitlines()
    in_block = False
    block = []
    start = 0
    for number, line in enumerate(lines, 1):
        if line.lstrip().startswith("```"):
            if in_block:
                yield start, block
                block = []
                in_block = False
            else:
                in_block = True
                start = number
                block = []
            continue
        if in_block:
            block.append(line)
    if in_block:
        raise AssertionError(
            "README.md has an unclosed code block from line %d." % start
        )


def _current_version() -> str:
    text = PUBSPEC.read_text(encoding="utf-8")
    match = re.search(r"^version:\s*(\d+\.\d+\.\d+)\+", text, re.MULTILINE)
    if match is None:
        raise AssertionError("pubspec.yaml has no version line.")
    return match.group(1)


# FB Changed (20261229): replaced the partial Markdown parser with one compact
# line check. It marks comment and fenced code lines, then tests the lines
# beside each comment run for a split list or paragraph.
# FB Changed (20261230): moved the scanner to tool/markdown_checks.py so the
# README and docs checks share one copy. The old lines are kept, commented, for
# history.
# LIST_RE = re.compile(r"^( *)([-*+]|\d+[.)])( +)(?=\S|$)")
# BLOCK_RE = re.compile(r"^\s*(?:#{1,6}\s|```|~~~|\||>|(?:[-*_]\s*){3,}$)")
#
#
# def _comment_split_lines(text: str):
#     lines = text.splitlines()
#     kind = [""] * len(lines)
#     fence = open_comment = 0
#     for i, item in enumerate(lines):
#         s = item.strip()
#         if open_comment:
#             kind[i], open_comment = "c", 0 if "-->" in item else open_comment
#         elif fence:
#             kind[i], fence = "f", 0 if s.startswith(fence) else fence
#         elif s.startswith(("```", "~~~")):
#             kind[i], fence = "f", s[:3]
#         elif item.lstrip().startswith("<!--"):
#             kind[i], open_comment = "c", 0 if "-->" in item else i + 1
#     if open_comment:
#         raise AssertionError("README.md has an unclosed HTML comment at line %d." % open_comment)
#     def mark(item):
#         m = LIST_RE.match(item)
#         return m and (len(m[1]), m.end(2) + len(m[3]), m[2] if m[2] in "-*+" else m[2][-1])
#     splits, i = [], 0
#     while i < len(lines):
#         if kind[i] != "c":
#             i += 1
#             continue
#         start = i
#         while i < len(lines) and kind[i] == "c":
#             i += 1
#         end = i - 1
#         indent = min((len(l) - len(l.lstrip()) for l in lines[start:end+1] if l.strip()[:4] == "<!--"), default=0)
#         p, code = start - 1, False
#         while p >= 0 and (kind[p] or not lines[p].strip()):
#             code = code or kind[p] == "f"
#             p -= 1
#         n = end + 1
#         while n < len(lines) and (kind[n] == "c" or not lines[n].strip()):
#             n += 1
#         if indent > 3 or p < 0 or n >= len(lines):
#             continue
#         prev, nxt = lines[p], lines[n]
#         pm, nm = mark(prev), mark(nxt)
#         pi, ni = len(prev) - len(prev.lstrip()), len(nxt) - len(nxt.lstrip())
#         is_fence = nxt.strip().startswith(("```", "~~~"))
#         adj = bool(0 < start and end + 1 < len(lines) and lines[start - 1].strip() and lines[end + 1].strip())
#         split = False
#         if pm and indent < pm[1]:
#             split = bool(nm and (nm[0], nm[2]) == (pm[0], pm[2])) or (is_fence and ni >= pm[1])
#             split = split or (not nm and not is_fence and not BLOCK_RE.match(nxt) and ni >= pm[1])
#             split = split or bool(adj and not BLOCK_RE.match(lines[end + 1]) and not mark(lines[end + 1]))
#         elif pi > 0 and indent < pi and not BLOCK_RE.match(prev):
#             split = bool(nm and (pi >= nm[1] or code)) or bool(not nm and is_fence and ni >= pi)
#             split = split or (not nm and not is_fence and not BLOCK_RE.match(nxt) and ni >= pi)
#         if adj and not BLOCK_RE.match(prev) and not BLOCK_RE.match(nxt):
#             a, b = lines[start - 1], lines[end + 1]
#             split = split or (not mark(a) and not mark(b) and not a.startswith(" ") and not b.startswith(" "))
#         if split:
#             splits.append(start + 1)
#     return splits
# FB Changed (20261230): the checks call the shared scanner now.
_comment_split_lines = _markdown_checks.comment_split_lines


class ReadmeChecksTest(unittest.TestCase):
    def test_html_comments_are_balanced(self) -> None:
        text = _readme_text()
        position = 0
        count = 0
        while True:
            start = text.find("<!--", position)
            if start == -1:
                break
            end = text.find("-->", start + 4)
            if end == -1:
                line = text.count("\n", 0, start) + 1
                self.fail("README.md has an unclosed HTML comment at line %d." % line)
            nested = text.find("<!--", start + 4, end)
            if nested != -1:
                line = text.count("\n", 0, nested) + 1
                self.fail("README.md has a nested HTML comment at line %d." % line)
            count += 1
            position = end + 3
        outside = _strip_html_comments(text)
        self.assertNotIn(
            "-->", outside, "README.md has an HTML comment close without an open."
        )
        self.assertGreater(count, 0)

    def test_active_markdown_has_no_hidden_history_notes(self) -> None:
        active = _strip_html_comments(_readme_text())
        self.assertNotIn("FB Changed", active)
        self.assertNotIn("are kept, commented, for history", active)
        self.assertNotIn("The old block is kept", active)

    def test_active_code_blocks_have_only_current_commands(self) -> None:
        active = _strip_html_comments(_readme_text())
        current = _current_version()
        blocks = list(_active_code_blocks(active))
        self.assertGreater(len(blocks), 0, "README.md has no active code blocks.")
        for start, block in blocks:
            joined = "\n".join(block)
            self.assertNotIn(
                "FB Changed",
                joined,
                "README.md code block near line %d shows a change note." % start,
            )
            self.assertNotIn("<!--", joined)
            self.assertNotIn("-->", joined)
            for line in block:
                self.assertFalse(
                    line.strip().startswith("#"),
                    "README.md code block near line %d has a visible comment: %s"
                    % (start, line.strip()),
                )
            for match in re.finditer(r"tempest-dashboard-(\d+\.\d+\.\d+)-", joined):
                self.assertEqual(
                    match.group(1),
                    current,
                    "README.md code block near line %d has an old file name: %s"
                    % (start, match.group(0)),
                )
            for match in re.finditer(r"\bv(\d+\.\d+\.\d+)\b", joined):
                self.assertEqual(
                    match.group(1),
                    current,
                    "README.md code block near line %d has an old tag: %s"
                    % (start, match.group(0)),
                )
            for match in re.finditer(
                r"pi-image-release-\d{4}-\d{2}-\d{2}-(\d+\.\d+\.\d+)", joined
            ):
                self.assertEqual(
                    match.group(1),
                    current,
                    "README.md code block near line %d has an old Pi tag: %s"
                    % (start, match.group(0)),
                )

    # FB Changed (20261229): added this check so a history comment cannot
    # split a Markdown list or paragraph in README.md.
    def test_history_comments_do_not_split_markdown_lists_or_paragraphs(self) -> None:
        lines = _comment_split_lines(_readme_text())
        self.assertEqual(
            [], lines, "README.md comments split Markdown near lines %s." % ", ".join(map(str, lines))
        )

    # FB Changed (20261229): simplified this sample check and cut duplicate
    # cases after the split helpers were reduced.
    # FB Changed (20261229): restored spaced list, nested code step and type
    # change samples so the split check stays covered.
    def test_comment_split_check_catches_broken_samples(self) -> None:
        note = "<!-- FB Changed (20261229): note -->"
        cases = (
            ("- one\nNOTE\n- two\n", True),
            ("- one\n\nNOTE\n\n- two\n", True),
            ("- one\nNOTE\ncontinues item\n", True),
            ("1. One\n2. Run:\n   NOTE\nNOTE\n   ```sh\n   x\n   ```\n3. Keep.\n", True),
            ("First,\nNOTE\nnext.\n", True),
            ("- one\nNOTE\n1. two\n", False),
            ("```\nText.\nNOTE\nText.\n```\n", False),
            ("1. One\n   NOTE\n   More.\n", False),
        )
        for sample, split in cases:
            self.assertEqual(split, bool(_comment_split_lines(sample.replace("NOTE", note))), sample)


if __name__ == "__main__":
    unittest.main()
