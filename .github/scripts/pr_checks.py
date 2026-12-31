"""Pull request checks: tests for new functions, and Dockerfile coverage.

Usage:
    python .github/scripts/pr_checks.py new-functions --base <git-ref>
    python .github/scripts/pr_checks.py dockerfile --base <git-ref>
"""

import argparse
import ast
import fnmatch
import json
import os
import re
import subprocess
import sys
import warnings
from pathlib import Path, PurePosixPath

EXEMPT_MARKER = "no-test-required"
SOURCE_SUFFIXES = (".py", ".m")


def git(*args):
    return subprocess.run(
        ["git", "-c", "core.quotepath=off", *args],
        check=True, capture_output=True, encoding="utf-8", errors="replace",
    ).stdout


def read(path):
    return Path(path).read_text(encoding="utf-8-sig", errors="replace")


def repository_files():
    listed = git("ls-files", "--cached", "--others", "--exclude-standard").splitlines()
    return [path for path in listed if Path(path).is_file() and not path.startswith(".github/")]


def is_test_file(path):
    file = PurePosixPath(path)
    if file.suffix == ".py":
        return file.stem.startswith("test_") or file.stem.endswith("_test") or "tests" in file.parts[:-1]
    return file.stem.startswith("test") or file.stem.endswith(("Test", "Tests"))


def python_functions(source):
    """Map qualified name to (bare name, line) for functions and methods."""
    found = {}

    def visit(node, prefix):
        for child in ast.iter_child_nodes(node):
            if isinstance(child, (ast.FunctionDef, ast.AsyncFunctionDef)):
                if not (child.name.startswith("__") and child.name.endswith("__")):
                    found[prefix + child.name] = (child.name, child.lineno)
            elif isinstance(child, ast.ClassDef):
                visit(child, f"{prefix}{child.name}.")
            else:
                visit(child, prefix)

    visit(ast.parse(source), "")
    return found


def strip_matlab(source):
    """Remove comments and string contents so they do not count as code."""
    source = re.sub(r"(?ms)^[ \t]*%\{[ \t]*$.*?^[ \t]*%\}[ \t]*$",
                    lambda match: "\n" * match[0].count("\n"), source)
    # A quote after a name, number or closing bracket is a transpose, not a string.
    token = re.compile(r"""(?<![\w)\]}.'])'(?:[^'\n]|'')*'|"(?:[^"\n]|"")*"|%.*""")
    return token.sub(lambda match: "" if match[0].startswith("%") else "''", source)


def matlab_functions(source):
    pattern = re.compile(r"^\s*function\s+(?:(?:\[[^\]]*\]|\w+)\s*=\s*)?([A-Za-z]\w*(?:\.\w+)?)")
    found = {}
    for number, line in enumerate(strip_matlab(source).splitlines(), 1):
        match = pattern.match(line)
        if match:
            found[match[1]] = (match[1], number)
    return found


def functions_in(path, source):
    return python_functions(source) if path.endswith(".py") else matlab_functions(source)


def tested_names(test_files):
    """Names used inside Python test functions, and called in MATLAB test files."""
    python_names, matlab_names = set(), set()
    for path in test_files:
        if path.endswith(".m"):
            code = re.sub(r"(?m)^\s*function\b.*$", "", strip_matlab(read(path)))
            matlab_names.update(re.findall(r"\b([A-Za-z]\w*)\s*\(", code))
            matlab_names.update(re.findall(r"@([A-Za-z]\w*)", code))
            continue
        for node in ast.walk(ast.parse(read(path))):
            if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)) and node.name.startswith("test"):
                for child in ast.walk(node):
                    if isinstance(child, ast.Name):
                        python_names.add(child.id)
                    elif isinstance(child, ast.Attribute):
                        python_names.add(child.attr)
    return {".py": python_names, ".m": matlab_names}


def previous_paths(base):
    """Map each changed path to its path at the base ref (None if added)."""
    changes = {}
    for line in git("diff", "--name-status", "-M", base).splitlines():
        status, *paths = line.split("\t")
        changes[paths[-1]] = None if status[0] in "AC" else paths[0]
    for path in git("ls-files", "--others", "--exclude-standard").splitlines():
        changes[path] = None
    return changes


def summarize(title, lines):
    text = "\n".join([f"### {title}", *lines, ""])
    print(text)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
            summary.write(text + "\n")


def check_new_functions(base):
    files = [path for path in repository_files() if path.endswith(SOURCE_SUFFIXES)]
    tested = tested_names([path for path in files if is_test_file(path)])
    results, missing = [], 0

    for path, old_path in previous_paths(base).items():
        if path not in files or is_test_file(path):
            continue
        source = read(path)
        lines = source.splitlines()
        existing = functions_in(path, git("show", f"{base}:{old_path}")) if old_path else {}
        for qualified, (name, line) in functions_in(path, source).items():
            if qualified in existing or EXEMPT_MARKER in lines[line - 1]:
                continue
            if name in tested[PurePosixPath(path).suffix]:
                results.append(f"- OK: `{qualified}` ({path}:{line})")
            else:
                missing += 1
                results.append(f"- **Missing test**: `{qualified}` ({path}:{line})")
                print(f"::error file={path},line={line}::No test uses new function '{qualified}'")

    summarize("Tests for new functions", results or ["No new functions."])
    return 1 if missing else 0


def local_imports(entry):
    """Return the entry script and every repository module it imports."""
    pending, seen = [entry], set()
    while pending:
        path = pending.pop()
        if path in seen:
            continue
        seen.add(path)
        for node in ast.walk(ast.parse(read(path))):
            if isinstance(node, ast.Import):
                modules = [alias.name for alias in node.names]
            elif isinstance(node, ast.ImportFrom):
                package = list(PurePosixPath(path).parts[:-node.level]) if node.level else []
                base = ".".join(package + ([node.module] if node.module else []))
                modules = [base] + [f"{base}.{alias.name}".strip(".") for alias in node.names]
            else:
                continue
            for module in filter(None, modules):
                parts = module.split(".")
                for end in range(1, len(parts) + 1):
                    stem = "/".join(parts[:end])
                    pending.extend(c for c in (f"{stem}.py", f"{stem}/__init__.py") if Path(c).is_file())
    return seen


def copy_sources(dockerfile):
    joined = re.sub(r"\\\r?\n", " ", dockerfile)
    sources = []
    for line in joined.splitlines():
        match = re.match(r"\s*(?:COPY|ADD)\s+(.*)", line, re.IGNORECASE)
        if not match or "--from=" in match[1]:
            continue
        rest = re.sub(r"--\S+\s+", "", match[1]).strip()
        arguments = json.loads(rest) if rest.startswith("[") else rest.split()
        sources.extend(re.sub(r"^(\./|/)+", "", item).rstrip("/") or "." for item in arguments[:-1])
    return sources


def is_copied(path, sources):
    candidates = [path, *(str(parent) for parent in PurePosixPath(path).parents)]
    return any(fnmatch.fnmatchcase(item, source) for source in sources for item in candidates)


def check_dockerfile(base):
    sources = copy_sources(read("Dockerfile"))
    missing = sorted(path for path in local_imports("app.py") if not is_copied(path, sources))
    changed = previous_paths(base)
    results = []
    for path in missing:
        results.append(f"- **Dockerfile needs a change**: `{path}` is imported by the app but never copied")
        print(f"::error file=Dockerfile::'{path}' is imported by the app but not copied into the image")
    if "Dockerfile" in changed:
        results.append("- The Dockerfile changed in this pull request; please review it.")
    elif "requirements.txt" in changed:
        results.append("- `requirements.txt` changed; check whether the image needs new system packages.")
    summarize("Dockerfile", results or ["All local modules are copied; no Dockerfile changes detected."])
    return 1 if missing else 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("check", choices=["new-functions", "dockerfile"])
    parser.add_argument("--base", required=True, help="git ref to compare against")
    args = parser.parse_args()
    # Escape-sequence warnings from parsed files would bury the report.
    warnings.simplefilter("ignore", SyntaxWarning)
    check = check_new_functions if args.check == "new-functions" else check_dockerfile
    return check(args.base)


if __name__ == "__main__":
    sys.exit(main())
