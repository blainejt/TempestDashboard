# FB Changed (20261226): added this test file. It parses the GitHub Actions
# workflow files and checks that the test and release smoke jobs are wired with
# the right commands and read-only permissions.

from pathlib import Path
import unittest

try:
    import yaml
except ImportError as exc:  # pragma: no cover - depends on the host
    raise RuntimeError(
        "The workflow tests need PyYAML. Install it with python3-yaml or pyyaml."
    ) from exc

ROOT = Path(__file__).resolve().parents[2]
WORKFLOWS = ROOT / ".github" / "workflows"


def _workflow_names():
    names = [path.name for path in sorted(WORKFLOWS.glob("*.yml"))]
    names.extend(path.name for path in sorted(WORKFLOWS.glob("*.yaml")))
    return names


def _load_workflow(name: str):
    path = WORKFLOWS / name
    if not path.is_file():
        raise AssertionError("Missing workflow file: %s" % name)
    text = path.read_text(encoding="utf-8")
    try:
        data = yaml.load(text, Loader=yaml.BaseLoader)
    except yaml.YAMLError as exc:
        raise AssertionError("Workflow %s is not valid YAML: %s" % (name, exc)) from exc
    if not isinstance(data, dict):
        raise AssertionError("Workflow %s is not a YAML mapping." % name)
    return data


def _job_needs(job):
    needs = job.get("needs")
    if isinstance(needs, list):
        return [str(item).strip() for item in needs if str(item).strip()]
    if isinstance(needs, str):
        return [item.strip() for item in needs.split(",") if item.strip()]
    return []


def _run_text(job):
    steps = job.get("steps")
    if not isinstance(steps, list):
        return ""
    parts = []
    for step in steps:
        if isinstance(step, dict) and isinstance(step.get("run"), str):
            parts.append(step["run"])
    return "\n".join(parts)


def _uses_values(workflow):
    values = []
    for job in workflow.get("jobs", {}).values():
        if not isinstance(job, dict):
            continue
        steps = job.get("steps")
        if not isinstance(steps, list):
            continue
        for step in steps:
            if isinstance(step, dict) and isinstance(step.get("uses"), str):
                values.append(step["uses"])
    return values


class WorkflowFilesTest(unittest.TestCase):
    def test_all_workflow_files_parse_and_have_jobs(self) -> None:
        names = _workflow_names()
        self.assertGreater(len(names), 0, "No workflow files were found.")
        for name in names:
            workflow = _load_workflow(name)
            jobs = workflow.get("jobs")
            self.assertIsInstance(jobs, dict, "%s has no jobs mapping." % name)
            self.assertGreater(len(jobs), 0, "%s has no jobs." % name)
            for job_name, job in jobs.items():
                self.assertIsInstance(
                    job, dict, "%s job %s is not a mapping." % (name, job_name)
                )

    def test_release_smoke_jobs_are_wired_and_read_only(self) -> None:
        rules = {
            "release.yml": {
                "needs": {"release", "update-github-pages", "update-pi-images"},
                "script": "tool/smoke_release.py app-release",
                "args": ["--repo-root .", "--pages-branch github_pages"],
            },
            "sd-image.yml": {
                "needs": {"publish", "update-github-pages"},
                "script": "tool/smoke_release.py pi-release",
                "args": [
                    "--pages-branch github_pages",
                    "--seed-file main/docs/_data/release.yml",
                ],
            },
            "finish-release.yml": {
                "needs": {"validate", "update-github-pages", "update-pi-images"},
                "script": "tool/smoke_release.py app-release",
                "args": ["--repo-root .", "--pages-branch github_pages"],
            },
        }
        for name, rule in rules.items():
            workflow = _load_workflow(name)
            jobs = workflow.get("jobs")
            self.assertIsInstance(jobs, dict)
            job = jobs.get("smoke-release")
            self.assertIsInstance(
                job, dict, "%s has no smoke-release job." % name
            )
            self.assertTrue(
                rule["needs"].issubset(set(_job_needs(job))),
                "%s smoke-release needs %s, found %s."
                % (name, sorted(rule["needs"]), _job_needs(job)),
            )
            self.assertEqual(
                job.get("permissions"),
                {"contents": "read"},
                "%s smoke-release must be read-only." % name,
            )
            run_text = _run_text(job)
            self.assertIn(rule["script"], run_text, "%s smoke-release command." % name)
            self.assertIn("--tag", run_text, "%s smoke-release tag." % name)
            for arg in rule["args"]:
                self.assertIn(arg, run_text, "%s smoke-release argument %s." % (name, arg))

    def test_check_release_workflow_is_manual_and_read_only(self) -> None:
        workflow = _load_workflow("check-release.yml")
        triggers = workflow.get("on")
        self.assertIsInstance(triggers, dict, "check-release.yml has no triggers.")
        self.assertIn("workflow_dispatch", triggers)
        inputs = triggers["workflow_dispatch"].get("inputs")
        self.assertIsInstance(inputs, dict, "check-release.yml has no inputs.")
        self.assertIn("tag", inputs, "check-release.yml has no tag input.")
        self.assertEqual(str(inputs["tag"].get("required")).lower(), "true")
        self.assertEqual(workflow.get("permissions"), {"contents": "read"})
        jobs = workflow.get("jobs")
        self.assertIsInstance(jobs, dict)
        job = jobs.get("smoke-check")
        self.assertIsInstance(job, dict, "check-release.yml has no smoke-check job.")
        self.assertEqual(job.get("permissions"), {"contents": "read"})
        run_text = _run_text(job)
        self.assertIn("tool/smoke_release.py app-release", run_text)
        self.assertIn("tool/smoke_release.py pi-release", run_text)
        for forbidden in (
            "git push",
            "git commit",
            "update_github_pages.py",
            "update_pi_release.py",
        ):
            self.assertNotIn(forbidden, run_text)

    def test_test_workflow_runs_python_and_flutter_checks(self) -> None:
        workflow = _load_workflow("test.yml")
        triggers = workflow.get("on")
        self.assertIsInstance(triggers, dict, "test.yml has no triggers.")
        for trigger in ("push", "pull_request"):
            self.assertIn(trigger, triggers, "test.yml has no %s trigger." % trigger)
            branches = triggers[trigger].get("branches")
            self.assertIn("main", branches, "test.yml %s must target main." % trigger)
        self.assertEqual(workflow.get("permissions"), {"contents": "read"})
        release = _load_workflow("release.yml")
        self.assertEqual(
            workflow.get("env", {}).get("FLUTTER_VERSION"),
            release.get("env", {}).get("FLUTTER_VERSION"),
            "test.yml and release.yml must use the same Flutter version.",
        )
        jobs = workflow.get("jobs")
        self.assertIsInstance(jobs, dict)
        all_runs = "\n".join(_run_text(job) for job in jobs.values())
        for command in (
            "flutter pub get",
            "flutter analyze --no-pub",
            "flutter test --no-pub",
            "python3 -m unittest discover -s tool/tests -v",
        ):
            self.assertIn(command, all_runs, "test.yml must run %s." % command)
        self.assertIn("import yaml", all_runs, "test.yml must install PyYAML when missing.")
        release_actions = [
            value
            for value in _uses_values(release)
            if value.startswith("subosito/flutter-action@")
        ]
        test_actions = [
            value
            for value in _uses_values(workflow)
            if value.startswith("subosito/flutter-action@")
        ]
        # FB Changed (20261226): release.yml uses the pinned action in more than
        # one job, so check that test.yml has one action and that it is in the
        # release workflow list. The old equality check is kept, commented, for
        # history.
        # self.assertEqual(
        #     test_actions,
        #     release_actions,
        #     "test.yml and release.yml must pin the same Flutter action.",
        # )
        self.assertEqual(
            len(test_actions),
            1,
            "test.yml must have one pinned Flutter action.",
        )
        self.assertIn(
            test_actions[0],
            release_actions,
            "test.yml and release.yml must pin the same Flutter action.",
        )

    # FB Changed (20261228): added this test. It checks that release.yml runs
    # the version consistency test in a validate job and that all four build
    # jobs wait for it, so a v* tag cannot build or publish with version files
    # that do not match.
    def test_release_workflow_validates_versions_before_builds(self) -> None:
        workflow = _load_workflow("release.yml")
        jobs = workflow.get("jobs")
        self.assertIsInstance(jobs, dict, "release.yml has no jobs mapping.")
        validate = jobs.get("validate")
        self.assertIsInstance(validate, dict, "release.yml has no validate job.")
        self.assertIn(
            "flutter test --no-pub test/version_consistency_test.dart",
            _run_text(validate),
            "release.yml validate job must run the version consistency test.",
        )
        for name in (
            "build-windows",
            "build-android",
            "build-linux-x64",
            "build-linux-arm64",
        ):
            job = jobs.get(name)
            self.assertIsInstance(job, dict, "release.yml has no %s job." % name)
            self.assertIn(
                "validate",
                _job_needs(job),
                "release.yml %s job must wait for validate." % name,
            )

    # FB Changed (20261228): added this test. It checks that test.yml runs the
    # version consistency guard on every push and pull request, so version
    # drift fails before a release tag is made.
    def test_test_workflow_runs_version_guard_on_push_and_pull_request(self) -> None:
        workflow = _load_workflow("test.yml")
        triggers = workflow.get("on")
        self.assertIsInstance(triggers, dict, "test.yml has no triggers.")
        for trigger in ("push", "pull_request"):
            self.assertIn(trigger, triggers, "test.yml has no %s trigger." % trigger)
        jobs = workflow.get("jobs")
        self.assertIsInstance(jobs, dict, "test.yml has no jobs mapping.")
        flutter = jobs.get("flutter-checks")
        self.assertIsInstance(
            flutter, dict, "test.yml has no flutter-checks job."
        )
        self.assertIn(
            "flutter test --no-pub test/version_consistency_test.dart",
            _run_text(flutter),
            "test.yml flutter-checks job must run the version consistency test.",
        )

    # FB Changed (20261231): added this test. It checks that release.yml runs
    # the full Python and Flutter test gate on Linux in the validate job, and
    # that every build job and the release job still wait for it, so a failing
    # test stops a release before anything is built or published.
    def test_release_workflow_runs_full_test_gate_before_builds(self) -> None:
        workflow = _load_workflow("release.yml")
        jobs = workflow.get("jobs")
        self.assertIsInstance(jobs, dict, "release.yml has no jobs mapping.")
        validate = jobs.get("validate")
        self.assertIsInstance(validate, dict, "release.yml has no validate job.")
        self.assertEqual(
            validate.get("runs-on"),
            "ubuntu-latest",
            "release.yml validate job must run on Linux.",
        )
        run_text = _run_text(validate)
        self.assertIn(
            "import yaml",
            run_text,
            "release.yml validate must install PyYAML when missing.",
        )
        run_lines = [line.strip() for line in run_text.splitlines()]
        for line in (
            "python3 -m unittest discover -s tool/tests -v",
            "flutter pub get",
            "flutter analyze --no-pub",
            "flutter test --no-pub test/version_consistency_test.dart",
            "flutter test --no-pub",
        ):
            self.assertIn(
                line,
                run_lines,
                "release.yml validate job must run %s." % line,
            )
        for name in (
            "build-windows",
            "build-android",
            "build-linux-x64",
            "build-linux-arm64",
        ):
            job = jobs.get(name)
            self.assertIsInstance(job, dict, "release.yml has no %s job." % name)
            self.assertIn(
                "validate",
                _job_needs(job),
                "release.yml %s job must wait for validate." % name,
            )
        release = jobs.get("release")
        self.assertIsInstance(release, dict, "release.yml has no release job.")
        for needed in (
            "build-windows",
            "build-android",
            "build-linux-x64",
            "build-linux-arm64",
        ):
            self.assertIn(
                needed,
                _job_needs(release),
                "release.yml release job must wait for %s." % needed,
            )


if __name__ == "__main__":
    unittest.main()
