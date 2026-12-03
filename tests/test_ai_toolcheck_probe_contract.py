"""Probe contract tests: expected exit codes, output markers, and per-probe args."""

from __future__ import annotations

import sys

from conftest import load_script_module


ai_toolcheck = load_script_module("scripts/misc/ai_toolcheck.py", "ai_toolcheck_probe_contract_test")


def test_expected_nonzero_exit_and_output_contract_are_found():
    result = ai_toolcheck.check_command(
        {"command": sys.executable, "args": ["-c", "import sys; print('usage ok'); sys.exit(1)"]},
        {
            "type": "command",
            "timeout_ms": 5000,
            "expected_exit_codes": [1],
            "output_contains": "usage ok",
            "output_not_contains": "manifest error",
        },
    )

    assert result["status"] == "FOUND"


def test_rejected_probe_output_is_failure():
    result = ai_toolcheck.check_command(
        {"command": sys.executable, "args": ["-c", "print('manifest error')"]},
        {"type": "command", "timeout_ms": 5000, "output_not_contains": "manifest error"},
    )

    assert result["status"] == "FAIL"
    assert "rejected output found" in result["detail"]


def test_probe_args_override_tool_usage_args():
    result = ai_toolcheck.check_command(
        {"command": sys.executable, "args": ["-c", "raise SystemExit(9)"]},
        {
            "type": "command",
            "args": ["-c", "print('probe ok')"],
            "timeout_ms": 5000,
            "output_contains": "probe ok",
        },
    )

    assert result["status"] == "FOUND"
