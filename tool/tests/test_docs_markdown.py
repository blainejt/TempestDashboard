# FB Changed (20261230): added this test file. It checks that no HTML
# comment in docs/*.md ends in --> directly before a table row. A kramdown
# table needs a blank line before it, so this layout shows the table as plain
# text on the GitHub Pages site.

from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
DOCS = ROOT / "docs"


# FB Changed (20261230): added this helper. It returns the line number of each
# HTML comment close that sits directly before a table row. It skips fenced
# code blocks and only counts a --> that closes an HTML comment.
def _comment_before_table_lines(text: str):
    lines = text.splitlines()
    hits = []
    in_fence = ""
    in_comment = False
    for index, line in enumerate(lines):
        stripped = line.strip()
        if in_fence:
            if stripped.startswith(in_fence):
                in_fence = ""
            continue
        if not in_comment and stripped.startswith(("```", "~~~")):
            in_fence = stripped[:3]
            continue
        rest = line
        ends_with_comment = False
        while rest:
            if in_comment:
                end = rest.find("-->")
                if end == -1:
                    break
                in_comment = False
                rest = rest[end + 3:]
            else:
                start = rest.find("<!--")
                if start == -1:
                    break
                after = rest[start + 4:]
                end = after.find("-->")
                if end == -1:
                    in_comment = True
                    break
                rest = after[end + 3:]
            if not rest.strip():
                ends_with_comment = True
                break
        if (
            ends_with_comment
            and index + 1 < len(lines)
            and lines[index + 1].lstrip().startswith("|")
        ):
            hits.append(index + 1)
    return hits


class DocsMarkdownTablesTest(unittest.TestCase):
    # FB Changed (20261230): added this check so a comment directly before a
    # docs table fails the tool tests before the GitHub Pages sync runs.
    def test_html_comments_do_not_sit_directly_before_table_rows(self) -> None:
        files = sorted(DOCS.glob("*.md"))
        self.assertGreater(len(files), 0, "No Markdown files were found in docs/.")
        problems = []
        for path in files:
            try:
                text = path.read_text(encoding="utf-8")
            except (OSError, UnicodeError) as exc:
                self.fail("Could not read %s: %s" % (path.relative_to(ROOT), exc))
            for line_number in _comment_before_table_lines(text):
                try:
                    # FB Changed (20261230): kept the old direct call commented
                    # and added a fallback for files outside the repository root.
                    # relative = path.relative_to(ROOT).as_posix()
                    relative = path.relative_to(ROOT).as_posix()
                except ValueError:
                    relative = path.as_posix()
                problems.append("%s:%d" % (relative, line_number))
        self.assertEqual(
            [],
            problems,
            "Add a blank line between the HTML comment and the table row at: %s"
            % ", ".join(problems),
        )

    # FB Changed (20261230): added this sample check to prove the helper catches
    # one-line and multi-line comments and ignores code fences and plain text.
    def test_comment_before_table_check_catches_broken_samples(self) -> None:
        broken_one_line = "<!-- note -->\n| a | b |\n| --- | --- |\n"
        broken_multi_line = "<!-- note\nmore\n-->\n| a | b |\n| --- | --- |\n"
        valid = (
            "<!-- note -->\n\n| a | b |\n| --- | --- |\n"
            "```\n-->\n| code |\n```\n"
            "text -->\n| a | b |\n"
        )
        self.assertEqual([1], _comment_before_table_lines(broken_one_line))
        self.assertEqual([3], _comment_before_table_lines(broken_multi_line))
        self.assertEqual([], _comment_before_table_lines(valid))


if __name__ == "__main__":
    unittest.main()
