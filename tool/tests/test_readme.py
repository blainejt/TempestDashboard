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


if __name__ == "__main__":
    unittest.main()
