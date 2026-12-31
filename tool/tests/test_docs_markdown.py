# FB Changed (20261230): added this test file. It checks that no HTML
# comment in docs/*.md ends in --> directly before a table row. A kramdown
# table needs a blank line before it, so this layout shows the table as plain
# text on the GitHub Pages site.
# FB Changed (20261230): the scanner moved to tool/markdown_checks.py so this
# test and the README and GitHub Pages checks share one copy. The old local
# helper is kept, commented, for history.

from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
DOCS = ROOT / "docs"
# FB Changed (20261230): import the shared Markdown scanner from tool/.
TOOL_DIR = Path(__file__).resolve().parents[1]
if str(TOOL_DIR) not in sys.path:
    sys.path.insert(0, str(TOOL_DIR))

# FB Changed (20261230): the shared scanner replaces the old local helper.
import markdown_checks as _markdown_checks  # noqa: E402


# FB Changed (20261230): added this helper. It returns the line number of each
# HTML comment close that sits directly before a table row. It skips fenced
# code blocks and only counts a --> that closes an HTML comment.
# FB Changed (20261230): moved the helper to tool/markdown_checks.py. The old
# lines are kept, commented, for history.
# def _comment_before_table_lines(text: str):
#     lines = text.splitlines()
#     hits = []
#     in_fence = ""
#     in_comment = False
#     for index, line in enumerate(lines):
#         stripped = line.strip()
#         if in_fence:
#             if stripped.startswith(in_fence):
#                 in_fence = ""
#             continue
#         if not in_comment and stripped.startswith(("```", "~~~")):
#             in_fence = stripped[:3]
#             continue
#         rest = line
#         ends_with_comment = False
#         while rest:
#             if in_comment:
#                 end = rest.find("-->")
#                 if end == -1:
#                     break
#                 in_comment = False
#                 rest = rest[end + 3:]
#             else:
#                 start = rest.find("<!--")
#                 if start == -1:
#                     break
#                 after = rest[start + 4:]
#                 end = after.find("-->")
#                 if end == -1:
#                     in_comment = True
#                     break
#                 rest = after[end + 3:]
#             if not rest.strip():
#                 ends_with_comment = True
#                 break
#         if (
#             ends_with_comment
#             and index + 1 < len(lines)
#             and lines[index + 1].lstrip().startswith("|")
#         ):
#             hits.append(index + 1)
#     return hits
# FB Changed (20261230): calls in this file now use the shared helper.
_comment_before_table_lines = _markdown_checks.comment_before_table_lines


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

    # FB Changed (20261230): added this end-to-end check. It runs the real docs
    # test method on a temp folder with one broken file and expects a fail
    # message that names the file and line.
    def test_docs_folder_with_broken_table_fails_the_real_check(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "Broken.md").write_text(
                "<!-- old -->\n| a | b |\n| --- | --- |\n", encoding="utf-8"
            )
            with mock.patch.object(sys.modules[__name__], "DOCS", root):
                with self.assertRaises(AssertionError) as caught:
                    self.test_html_comments_do_not_sit_directly_before_table_rows()
            self.assertIn("Broken.md:1", str(caught.exception))

    # FB Changed (20261230): added this check. Inline code that shows a comment
    # start must not open a comment, so the next plain --> line stays plain
    # text and the table row below is valid.
    def test_inline_code_spans_are_ignored(self) -> None:
        sample = (
            "Use `<!-- note` in prose.\n"
            "-->\n"
            "| a | b |\n"
            "| --- | --- |\n"
        )
        self.assertEqual([], _comment_before_table_lines(sample))

    # FB Changed (20261230): added this check for the shared helper exports.
    def test_shared_markdown_helpers_are_available(self) -> None:
        self.assertEqual(
            "Use " + " " * 12 + "in prose.",
            _markdown_checks.strip_inline_code("Use `<!-- note` in prose."),
        )
        self.assertEqual([], _markdown_checks.comment_split_lines("text\n"))
        self.assertEqual(
            [2],
            _markdown_checks.comment_split_lines("- one\n<!-- note -->\n- two\n"),
        )

    # FB Changed (20261230): added direct checks for the shared Markdown state
    # machine, including comments, fences, inline code and unclosed comments.
    def test_shared_scan_markdown_contract(self) -> None:
        sample = (
            "text\n"
            "```sh\n"
            "<!-- code -->\n"
            "```\n"
            "<!-- note\n"
            "more\n"
            "-->\n"
            "| a | b |\n"
        )
        kinds, ends, unclosed = _markdown_checks.scan_markdown(sample)
        self.assertEqual(["", "f", "f", "f", "c", "c", "c", ""], kinds)
        self.assertEqual(
            [False, False, False, False, False, False, True, False], ends
        )
        self.assertEqual(0, unclosed)
        self.assertEqual([7], _markdown_checks.comment_before_table_lines(sample))
        fence_in_comment = "<!--\n```sh\n-->\n"
        self.assertEqual(
            ["c", "c", "c"],
            _markdown_checks.scan_markdown(fence_in_comment)[0],
        )
        inline_comment = "- one\n<!-- note `-->`\n- two\n"
        kinds, ends, unclosed = _markdown_checks.scan_markdown(inline_comment)
        self.assertEqual(["", "c", ""], kinds)
        self.assertEqual([False, False, False], ends)
        self.assertEqual(0, unclosed)
        self.assertEqual([2], _markdown_checks.comment_split_lines(inline_comment))
        mid_line = "text <!-- note -->\n| a | b |\n"
        kinds, ends, unclosed = _markdown_checks.scan_markdown(mid_line)
        self.assertEqual(["", ""], kinds)
        self.assertEqual([True, False], ends)
        self.assertEqual([1], _markdown_checks.comment_before_table_lines(mid_line))
        kinds, ends, unclosed = _markdown_checks.scan_markdown("text <!-- note\n")
        self.assertEqual([""], kinds)
        self.assertEqual(0, unclosed)
        unclosed = "<!-- open\nmore\n"
        self.assertEqual(1, _markdown_checks.scan_markdown(unclosed)[2])
        with self.assertRaises(AssertionError) as caught:
            _markdown_checks.comment_split_lines(unclosed)
        self.assertIn("unclosed HTML comment at line 1", str(caught.exception))


if __name__ == "__main__":
    unittest.main()
