from __future__ import annotations

from conftest import load_script_module


lab_healthcheck = load_script_module(
    "scripts/misc/lab_healthcheck.py", "lab_healthcheck_test"
)


def test_iter_python_sources_excludes_installed_tool_trees(tmp_path):
    included = [
        tmp_path / "scripts" / "check.py",
        tmp_path / "tests" / "test_check.py",
        tmp_path / "tools" / "skills" / "mcp" / "server.py",
    ]
    excluded = [
        tmp_path / "tools" / "common" / "msys64" / "vendor.py",
        tmp_path / "tools" / "ctf-website" / "exploitdb" / "vendor.py",
        tmp_path / "tools" / "skills" / "mcp" / ".venv" / "dependency.py",
    ]

    for path in included + excluded:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("pass\n", encoding="utf-8")

    discovered = set(lab_healthcheck.iter_python_sources(tmp_path))

    assert discovered == set(included)
