from __future__ import annotations

import json
import re
import sys
from pathlib import Path

from conftest import load_script_module


ai_toolcheck = load_script_module("scripts/misc/ai_toolcheck.py", "ai_toolcheck_test")
ai_tool = load_script_module("scripts/misc/ai_tool.py", "ai_tool_test")


def test_sanitize_payload_removes_machine_paths(monkeypatch, tmp_path):
    private_root = r"E:\ReverseLab"
    monkeypatch.setenv("REVERSELAB_PRIVATE_ROOTS", private_root)
    report = tmp_path / "reports" / "misc" / "toolcheck.json"
    report.parent.mkdir(parents=True)
    report.write_text("{}", encoding="utf-8")

    payload = {
        "registry": str(report),
        "results": [
            {
                "path": "C:" + r"\Users\alice\.cursor\secret.txt",
                "detail": rf"created under {private_root}\reports\misc",
            }
        ],
    }

    sanitized = ai_toolcheck.sanitize_payload(payload, tmp_path)

    assert sanitized["registry"] == "reports/misc/toolcheck.json"
    assert "<user>" in sanitized["results"][0]["path"]
    assert "<private-root>" in sanitized["results"][0]["detail"]


def test_allow_nonzero_command_is_warning_not_failure():
    result = ai_toolcheck.check_command(
        {"command": sys.executable, "args": ["-c", "import sys; print('allowed'); sys.exit(2)"]},
        {"type": "command", "timeout_ms": 5000, "allow_nonzero": True},
    )

    assert result["status"] == "FOUND_WITH_WARN"
    assert "nonzero allowed" in result["detail"]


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


def test_proxy_pipeline_external_probe_is_warning_on_connectivity_failure():
    registry = json.loads(
        (ai_toolcheck.ROOT / "tools" / "ai-tool-registry.json").read_text(encoding="utf-8")
    )
    tool = next(item for item in registry["tools"] if item["id"] == "misc.proxy_pipeline")

    assert tool["safe_probe"]["allow_nonzero"] is True

def test_optional_tool_policy_skips_missing_by_default_but_fails_in_strict_mode():
    tools = [{"id": "misc.wabt", "optional": True}]
    default_result = {"status": "MISSING", "detail": "not found"}
    strict_result = {"status": "MISSING", "detail": "not found"}

    ai_toolcheck.apply_optional_policy(tools, [default_result], strict=False)
    ai_toolcheck.apply_optional_policy(tools, [strict_result], strict=True)

    assert default_result["status"] == "SKIPPED"
    assert strict_result["status"] == "MISSING"


def test_render_md_includes_board_summary():
    payload = {
        "time": "2026-01-01T00:00:00+00:00",
        "registry": "tools/ai-tool-registry.json",
        "overall": "PASS",
        "found": 2,
        "warn": 1,
        "bad": 0,
        "boards": {"misc": {"FOUND": 1, "FOUND_WITH_WARN": 1}},
        "results": [
            {
                "status": "FOUND_WITH_WARN",
                "board": "misc",
                "id": "misc.proxy_test",
                "launch_mode": "cli",
                "ai_callable": True,
                "detail": "exit=1 (nonzero allowed)",
                "path": "python",
            }
        ],
    }

    markdown = ai_toolcheck.render_md(payload)

    assert "## Board Summary" in markdown
    assert "FOUND_WITH_WARN" in markdown
    assert "| misc | 1 | 1 |" in markdown


def test_backslash_file_probe_is_normalized(monkeypatch, tmp_path):
    monkeypatch.setattr(ai_toolcheck, "ROOT", tmp_path)
    target = tmp_path / "tools" / "bin" / "ai_tool.bat"
    target.parent.mkdir(parents=True)
    target.write_text("@echo off\n", encoding="utf-8")

    result = ai_toolcheck.check_file({}, {"path": "tools\\bin\\ai_tool.bat"})

    assert result["status"] == "FOUND"
    assert Path(result["path"]) == target


def test_windows_wrapper_command_uses_posix_sibling_on_unix(monkeypatch, tmp_path):
    monkeypatch.setattr(ai_toolcheck, "ROOT", tmp_path)
    wrapper = tmp_path / "tools" / "bin" / "sample_tool"
    wrapper.parent.mkdir(parents=True)
    wrapper.write_text("#!/usr/bin/env sh\necho wrapper\n", encoding="utf-8")

    argv = ai_toolcheck.command_argv("tools\\bin\\sample_tool.bat", ["--version"])

    if sys.platform.startswith("win"):
        assert argv[:2] == [ai_toolcheck.os.environ.get("COMSPEC", "cmd.exe"), "/c"]
    else:
        assert argv[-2:] == [str(wrapper), "--version"] or argv[-3:] == [
            ai_toolcheck.os.environ.get("SHELL", "sh"),
            str(wrapper),
            "--version",
        ]


def test_platform_limited_tool_is_skipped_on_other_platform(monkeypatch):
    monkeypatch.setattr(ai_toolcheck, "current_platform", lambda: "linux")

    result = ai_toolcheck.check_tool(
        {
            "id": "windows.procmon",
            "board": "windows",
            "name": "Procmon",
            "platforms": ["windows"],
            "launch_mode": "gui",
            "command": "tools\\windows\\ProcessMonitor\\Procmon64.exe",
            "safe_probe": {"type": "file", "path": "tools\\windows\\ProcessMonitor\\Procmon64.exe"},
        }
    )

    assert result["status"] == "SKIPPED"
    assert "not supported on linux" in result["detail"]


def test_ai_tool_cmd_for_uses_posix_sibling_on_unix(monkeypatch, tmp_path):
    monkeypatch.setattr(ai_tool, "ROOT", tmp_path)
    wrapper = tmp_path / "tools" / "bin" / "ai_tool"
    wrapper.parent.mkdir(parents=True)
    wrapper.write_text("#!/usr/bin/env sh\necho ok\n", encoding="utf-8")

    argv = ai_tool.cmd_for({"command": "tools\\bin\\ai_tool.bat"}, ["list"])

    if sys.platform.startswith("win"):
        assert argv[:2] == [ai_tool.os.environ.get("COMSPEC", "cmd.exe"), "/c"]
    else:
        assert str(wrapper) in argv


def test_windows_tool_wrappers_do_not_hardcode_drive_paths():
    wrappers = (ai_toolcheck.ROOT / "tools" / "bin").glob("*.bat")
    offenders = []
    for wrapper in wrappers:
        content = wrapper.read_text(encoding="utf-8", errors="replace")
        if re.search(r"[A-Za-z]:\\", content):
            offenders.append(wrapper.name)

    assert offenders == []


def test_native_reverse_wrappers_are_registered_for_safe_probing():
    registry = json.loads(
        (ai_toolcheck.ROOT / "tools" / "ai-tool-registry.json").read_text(encoding="utf-8")
    )
    registered = {item["id"] for item in registry["tools"]}

    assert {
        "system.go",
        "common.radare2",
        "common.rabin2",
        "common.gdb",
        "common.ghidra_mcp_bridge",
        "common.ghidra_mcp_extension",
        "common.ghidra_mcp_package",
        "general.binwalk",
        "general.qemu_x86_64",
        "general.qemu_arm",
        "general.qemu_mips",
        "general.wasm2wat",
        "android.adb",
        "android.apksigner",
        "android.zipalign",
        "windows.ilspycmd",
        "windows.goresym",
    } <= registered


def test_zipalign_usage_exit_is_an_expected_healthy_probe():
    registry = json.loads(
        (ai_toolcheck.ROOT / "tools" / "ai-tool-registry.json").read_text(encoding="utf-8")
    )
    tool = next(item for item in registry["tools"] if item["id"] == "android.zipalign")

    assert tool["safe_probe"]["expected_exit_codes"] == [2]
    assert tool["safe_probe"]["output_contains"] == "Zip alignment utility"
    assert "allow_nonzero" not in tool["safe_probe"]


def test_mitmproxy_probe_uses_reverse_python_environment():
    registry = json.loads(
        (ai_toolcheck.ROOT / "tools" / "ai-tool-registry.json").read_text(encoding="utf-8")
    )
    tool = next(item for item in registry["tools"] if item["id"] == "misc.mitmproxy_capture")

    assert tool["command"] == "tools\\bin\\reverse-python.bat"

def test_mobile_runtime_wrappers_use_reverse_python_environment():
    expected = {
        "frida.bat": "frida.exe",
        "frida-ps.bat": "frida-ps.exe",
        "frida-ls-devices.bat": "frida-ls-devices.exe",
        "objection.bat": "objection.exe",
    }

    for wrapper_name, executable in expected.items():
        content = (ai_toolcheck.ROOT / "tools" / "bin" / wrapper_name).read_text(
            encoding="utf-8", errors="replace"
        )
        assert rf"common\venvs\reverse_py312\Scripts\{executable}" in content


def test_android_runtime_dependencies_are_registered():
    registry = json.loads(
        (ai_toolcheck.ROOT / "tools" / "ai-tool-registry.json").read_text(encoding="utf-8")
    )
    tools = {item["id"]: item for item in registry["tools"]}
    expected = {
        "android.keytool": "keytool.bat",
        "android.frida_ls_devices": "frida-ls-devices.bat",
        "android.frida_python": "reverse-python.bat",
    }

    for tool_id, wrapper_name in expected.items():
        assert tools[tool_id]["command"] == rf"tools\bin\{wrapper_name}"
        assert tools[tool_id]["safe_probe"]["type"] == "command"
        assert (ai_toolcheck.ROOT / "tools" / "bin" / wrapper_name).is_file()

    assert tools["android.frida_python"]["safe_probe"]["output_contains"] == "17.16.4"


def test_android_frida_server_architectures_are_integrity_checked():
    registry = json.loads(
        (ai_toolcheck.ROOT / "tools" / "ai-tool-registry.json").read_text(encoding="utf-8")
    )
    tools = {item["id"]: item for item in registry["tools"]}

    for tool_id, arch in (
        ("android.frida_server_x86_64", "android-x86_64"),
        ("android.frida_server_arm64", "android-arm64"),
    ):
        probe = tools[tool_id]["safe_probe"]
        assert probe["type"] == "file"
        assert f"frida-server-17.16.4-{arch}" in probe["path"]
        assert re.fullmatch(r"[0-9A-F]{64}", probe["sha256"])


def test_frida_server_installer_supports_cache_only_arch_downloads():
    installer = (
        ai_toolcheck.ROOT / "scripts" / "android" / "install_frida_server.ps1"
    ).read_text(encoding="utf-8")

    assert '[switch]$DownloadOnly' in installer
    assert 'ValidateSet("android-x86_64", "android-arm64", "android-arm", "android-x86")' in installer
    assert "if ($DownloadOnly)" in installer


def test_frida_server_installer_adapts_to_adb_root_without_su():
    installer = (
        ai_toolcheck.ROOT / "scripts" / "android" / "install_frida_server.ps1"
    ).read_text(encoding="utf-8")

    assert '$uidCheck = Invoke-AdbShellCommand -Command "id -u"' in installer
    assert '$privilegeMode = "direct"' in installer
    assert 'Invoke-AdbShellCommand -Command "su -c \'id -u\'"' in installer
    assert 'Invoke-PrivilegedShellCommand -Command "chmod 755 $RemotePath"' in installer
    assert 'Invoke-PrivilegedShellCommand -Command "pidof frida-server"' in installer
    assert '& $AdbPath -s $Serial shell "su -c' not in installer


def test_radare2_companion_wrappers_are_registered():
    registry = json.loads(
        (ai_toolcheck.ROOT / "tools" / "ai-tool-registry.json").read_text(encoding="utf-8")
    )
    tools = {item["id"]: item for item in registry["tools"]}
    expected = {
        "common.radare2": "r2.bat",
        "common.rabin2": "rabin2.bat",
        "common.rasm2": "rasm2.bat",
        "common.radiff2": "radiff2.bat",
        "common.rahash2": "rahash2.bat",
        "common.rax2": "rax2.bat",
        "common.r2pm": "r2pm.bat",
    }

    for tool_id, wrapper_name in expected.items():
        assert tools[tool_id]["command"] == rf"tools\bin\{wrapper_name}"
        assert tools[tool_id]["safe_probe"]["type"] == "command"
        assert (ai_toolcheck.ROOT / "tools" / "bin" / wrapper_name).is_file()


def test_ghidra_wrappers_keep_user_data_out_of_repository():
    for wrapper_name in ("ghidra.bat", "ghidra-headless.bat"):
        content = (ai_toolcheck.ROOT / "tools" / "bin" / wrapper_name).read_text(
            encoding="utf-8", errors="replace"
        ).lower()
        assert "reverselab_ghidra_home" in content
        assert r"%localappdata%\reverselab\ghidra" in content
        assert ".reverselab-local" not in content
        assert 'set "userprofile=' not in content


def test_objection_installer_and_registry_use_reverse_python():
    installer = (
        ai_toolcheck.ROOT / "scripts" / "misc" / "install_optional_re_tools.ps1"
    ).read_text(encoding="utf-8")
    registry = json.loads(
        (ai_toolcheck.ROOT / "tools" / "ai-tool-registry.json").read_text(encoding="utf-8")
    )
    tool = next(item for item in registry["tools"] if item["id"] == "android.objection")

    assert '"objection>=1.12,<2"' in installer
    assert "import mitmproxy, objection, uncompyle6, yara" in installer
    assert tool["command"] == r"tools\bin\objection.bat"
    assert tool["args"] == ["version"]
    assert tool["safe_probe"]["path"] == (
        r"tools\common\venvs\reverse_py312\Scripts\objection.exe"
    )


def test_auxiliary_cli_wrappers_are_registered():
    registry = json.loads(
        (ai_toolcheck.ROOT / "tools" / "ai-tool-registry.json").read_text(encoding="utf-8")
    )
    tools = {item["id"]: item for item in registry["tools"]}
    expected = {
        "common.pwn": "pwn.bat",
        "common.checksec": "checksec.bat",
        "common.strings": "strings.bat",
        "common.objdump": "objdump.bat",
        "common.readelf": "readelf.bat",
        "common.nm": "nm.bat",
        "common.file": "file.bat",
        "common.make": "make.bat",
        "common.xxd": "xxd.bat",
    }

    for tool_id, wrapper_name in expected.items():
        assert tools[tool_id]["command"] == rf"tools\bin\{wrapper_name}"
        assert (ai_toolcheck.ROOT / "tools" / "bin" / wrapper_name).is_file()


def test_rax2_version_exit_is_an_expected_healthy_probe():
    registry = json.loads(
        (ai_toolcheck.ROOT / "tools" / "ai-tool-registry.json").read_text(encoding="utf-8")
    )
    tool = next(item for item in registry["tools"] if item["id"] == "common.rax2")

    assert tool["safe_probe"]["expected_exit_codes"] == [1]
