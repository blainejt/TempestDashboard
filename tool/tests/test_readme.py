# FB Changed (20261226): added this test file. It checks that README.md hides
# old history notes in HTML comments and keeps active code blocks runnable.

from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
README = ROOT / "README.md"
PUBSPEC = ROOT / "pubspec.yaml"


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


# FB Changed (20261229): added helpers that find HTML comments sitting
# between lines of one Markdown list or one Markdown paragraph. Such a comment
# splits the rendered list or paragraph into two blocks.
def _classify_readme_lines(text: str):
    lines = text.splitlines()
    clean_lines = list(lines)
    kinds = ["content"] * len(lines)
    in_fence = False
    fence_marker = ""
    index = 0
    while index < len(lines):
        line = lines[index]
        trimmed = line.strip()
        if in_fence:
            kinds[index] = "code"
            if trimmed.startswith(fence_marker):
                in_fence = False
            index += 1
            continue
        if trimmed.startswith("```") or trimmed.startswith("~~~"):
            kinds[index] = "code"
            in_fence = True
            fence_marker = trimmed[:3]
            index += 1
            continue
        start = line.find("<!--")
        if start == -1:
            if not trimmed:
                kinds[index] = "blank"
            index += 1
            continue
        end_index = index
        search_from = start + 4
        end = -1
        while end_index < len(lines):
            end = lines[end_index].find(
                "-->", search_from if end_index == index else 0
            )
            if end != -1:
                break
            end_index += 1
        if end == -1:
            raise AssertionError(
                "README.md has an unclosed HTML comment at line %d." % (index + 1)
            )
        if line[:start].strip() == "":
            for offset in range(index, end_index + 1):
                kinds[offset] = "comment"
        else:
            suffix = lines[end_index][end + 3 :]
            merged = (line[:start].rstrip() + " " + suffix.lstrip()).strip()
            clean_lines[index] = merged
            if not merged:
                kinds[index] = "blank"
            for offset in range(index + 1, end_index + 1):
                kinds[offset] = "comment"
        index = end_index + 1
    return lines, clean_lines, kinds


# FB Changed (20261229): returns the base indent, content indent and marker
# family of a Markdown list item, or None.
def _list_marker_info(line: str):
    match = re.match(r"^( *)([-*+]|\d+[.)])( +)(?=\S|$)", line)
    if match is None:
        return None
    base_indent = len(match.group(1))
    marker = match.group(2)
    content_indent = base_indent + len(marker) + len(match.group(3))
    family = marker if marker in "-*+" else marker[-1]
    return base_indent, content_indent, family


# FB Changed (20261229): returns True for a line that starts a non-list block.
def _starts_non_list_block(line: str) -> bool:
    stripped = line.strip()
    if re.match(r"^#{1,6}\s", stripped):
        return True
    if stripped.startswith("```") or stripped.startswith("~~~"):
        return True
    if stripped.startswith("|") or stripped.startswith(">"):
        return True
    if re.match(r"^(?:[-*_]\s*){3,}$", stripped):
        return True
    return False


# FB Changed (20261229): finds the list item above a comment, across blank
# lines and an indented code block inside the item.
def _list_item_above(clean_lines, kinds, index: int):
    current = index
    while current >= 0 and kinds[current] in ("blank", "comment"):
        current -= 1
    if current < 0:
        return None
    required_indent = 0
    if kinds[current] == "code":
        required_indent = len(clean_lines[current]) - len(
            clean_lines[current].lstrip(" ")
        )
        while current >= 0 and kinds[current] == "code":
            current -= 1
        while current >= 0 and kinds[current] in ("blank", "comment"):
            current -= 1
        if current < 0 or kinds[current] != "content":
            return None
    elif kinds[current] != "content":
        return None
    while current >= 0 and kinds[current] == "content":
        line = clean_lines[current]
        info = _list_marker_info(line)
        if info is not None:
            if required_indent and required_indent < info[1]:
                return None
            return info
        if _starts_non_list_block(line):
            return None
        current -= 1
    return None


# FB Changed (20261229): returns True if the next lines keep the same list
# going when the comment is ignored.
def _next_side_matches_list(
    clean_lines, kinds, index: int, info, adjacent_before: bool, adjacent_after: bool
) -> bool:
    base_indent, content_indent, family = info
    current = index
    while current < len(clean_lines) and kinds[current] in ("blank", "comment"):
        current += 1
    if current >= len(clean_lines):
        return False
    line = clean_lines[current]
    if kinds[current] != "content":
        return False
    next_info = _list_marker_info(line)
    if next_info is not None:
        next_base, next_content, next_family = next_info
        return next_base == base_indent and next_family == family
    if _starts_non_list_block(line):
        return False
    indent = len(line) - len(line.lstrip(" "))
    if indent >= content_indent:
        return True
    return adjacent_before and adjacent_after


# FB Changed (20261229): returns True for a plain paragraph line.
def _is_plain_paragraph_line(clean_lines, kinds, index: int) -> bool:
    if kinds[index] != "content":
        return False
    line = clean_lines[index]
    if not line.strip():
        return False
    if _list_marker_info(line) is not None:
        return False
    return not _starts_non_list_block(line)


# FB Changed (20261229): returns the comment start lines that split a list or
# paragraph. A comment indented at the list item content column stays inside
# the item and is not a split.
def _comment_split_lines(text: str):
    lines, clean_lines, kinds = _classify_readme_lines(text)
    split_lines = []
    index = 0
    while index < len(lines):
        if kinds[index] != "comment":
            index += 1
            continue
        start = index
        while index < len(lines) and kinds[index] == "comment":
            index += 1
        end = index - 1
        indents = [
            len(lines[offset]) - len(lines[offset].lstrip(" "))
            for offset in range(start, end + 1)
            if lines[offset].lstrip(" ").startswith("<!--")
        ]
        run_indent = min(indents) if indents else 0
        prev_info = _list_item_above(clean_lines, kinds, start - 1)
        adjacent_before = start > 0 and kinds[start - 1] == "content"
        adjacent_after = end + 1 < len(lines) and kinds[end + 1] == "content"
        list_split = (
            prev_info is not None
            and run_indent < prev_info[1]
            and _next_side_matches_list(
                clean_lines,
                kinds,
                end + 1,
                prev_info,
                adjacent_before,
                adjacent_after,
            )
        )
        paragraph_split = (
            start > 0
            and end + 1 < len(lines)
            and kinds[start - 1] == "content"
            and kinds[end + 1] == "content"
            and run_indent <= 3
            and prev_info is None
            and _is_plain_paragraph_line(clean_lines, kinds, start - 1)
            and _is_plain_paragraph_line(clean_lines, kinds, end + 1)
        )
        if list_split or paragraph_split:
            split_lines.append(start + 1)
    return split_lines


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
    def test_history_comments_do_not_split_markdown_lists_or_paragraphs(
        self,
    ) -> None:
        lines = _comment_split_lines(_readme_text())
        self.assertEqual(
            [],
            lines,
            "README.md has HTML comments near lines %s that split Markdown "
            "lists or paragraphs." % ", ".join(str(number) for number in lines),
        )

    # FB Changed (20261229): added this check so the split check itself is
    # known to catch broken list and paragraph samples and allow clean ones.
    def test_comment_split_check_catches_broken_samples(self) -> None:
        broken_samples = {
            "unordered list": "- one\n<!-- FB Changed (20261229): note -->\n- two\n",
            "spaced unordered list": (
                "- one\n- two\n\n"
                "<!-- FB Changed (20261229): note -->\n\n"
                "- three\n"
            ),
            "ordered list": "1. one\n<!-- FB Changed (20261229): note -->\n2. two\n",
            "spaced ordered list": (
                "1. one\n2. two\n\n"
                "<!-- FB Changed (20261229): note -->\n\n"
                "3. three\n"
            ),
            "blank before list comment": (
                "1. one\n\n"
                "<!-- FB Changed (20261229): note -->\n"
                "2. two\n"
            ),
            "blank after list comment": (
                "1. one\n"
                "<!-- FB Changed (20261229): note -->\n\n"
                "2. two\n"
            ),
            "ordered step after code block": (
                "9. Run the check:\n\n"
                "   ```sh\n   check\n   ```\n\n"
                "<!-- FB Changed (20261229): note -->\n"
                "10. Next step.\n"
            ),
            "paragraph": (
                "First line of the paragraph,\n"
                "<!-- FB Changed (20261229): note -->\n"
                "second line of the paragraph.\n"
            ),
        }
        for name, sample in broken_samples.items():
            with self.subTest(sample=name):
                self.assertNotEqual(
                    [],
                    _comment_split_lines(sample),
                    "The split check did not catch the broken %s sample." % name,
                )
        clean_samples = {
            "comment before list": (
                "Intro paragraph.\n\n"
                "<!-- FB Changed (20261229): note -->\n\n"
                "- one\n- two\n"
            ),
            "comment after list before paragraph": (
                "- one\n- two\n\n"
                "<!-- FB Changed (20261229): note -->\n\n"
                "Next paragraph.\n"
            ),
            "list type change": (
                "- one\n"
                "<!-- FB Changed (20261229): note -->\n"
                "1. two\n"
            ),
            "list item with indented comment": (
                "1. For example\n"
                "   <!-- FB Changed (20261229): note -->\n"
                "   More text in the item.\n"
            ),
            "paragraph with spaced comment": (
                "First line,\nsecond line.\n\n"
                "<!-- FB Changed (20261229): note -->\n\n"
                "Next paragraph.\n"
            ),
        }
        for name, sample in clean_samples.items():
            with self.subTest(sample=name):
                self.assertEqual(
                    [],
                    _comment_split_lines(sample),
                    "The split check flagged the clean %s sample." % name,
                )


if __name__ == "__main__":
    unittest.main()
