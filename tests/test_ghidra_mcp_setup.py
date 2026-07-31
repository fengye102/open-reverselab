from __future__ import annotations

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
GHIDRA_MCP = ROOT / "tools" / "skills" / "mcp" / "GhidraMCP"


def test_ghidra_mcp_patch_preserves_security_and_compatibility_fixes():
    patch = (GHIDRA_MCP / "patches" / "0001-ghidra-12.1.2-loopback.patch").read_text(
        encoding="utf-8"
    )

    assert "InetAddress.getLoopbackAddress()" in patch
    assert "+      <version>12.1.2</version>" in patch
    assert "-GHIDRA_MODULE_NAME=GhidraMCP" in patch
    assert "-GHIDRA_MODULE_DESC=An HTTP server plugin for Ghidra" in patch


def test_ghidra_mcp_readme_applies_patch_before_build():
    readme = (GHIDRA_MCP / "README.md").read_text(encoding="utf-8")

    apply_at = readme.index("apply ../patches/0001-ghidra-12.1.2-loopback.patch")
    build_at = readme.index("mvn -f tools/skills/mcp/GhidraMCP/upstream/pom.xml clean package")
    assert apply_at < build_at


def test_ghidra_mcp_bridge_patch_has_no_requests_dependency():
    patch = (GHIDRA_MCP / "patches" / "0002-bridge-stdlib-http.patch").read_text(
        encoding="utf-8"
    )
    readme = (GHIDRA_MCP / "README.md").read_text(encoding="utf-8")

    assert '-import requests' in patch
    assert 'from urllib.request import Request, urlopen' in patch
    assert "apply ../patches/0002-bridge-stdlib-http.patch" in readme


def test_project_mcp_config_reuses_reverselab_environment():
    config = (ROOT / ".mcp.json").read_text(encoding="utf-8")

    assert '"--project"' in config
    assert '"tools/skills/mcp/ReverseLabToolsMCP"' in config
    assert '"tools/skills/mcp/GhidraMCP/upstream/bridge_mcp_ghidra.py"' in config


def test_project_jshook_config_is_pinned_and_offline():
    config = json.loads((ROOT / ".mcp.json").read_text(encoding="utf-8"))
    server = config["mcpServers"]["jshook"]

    assert server["command"] == "node"
    assert server["args"] == [
        ".reverselab-local/jshook/node_modules/@jshookmcp/jshook/dist/index.mjs"
    ]
    assert server["env"]["JSHOOK_BASE_PROFILE"] == "search"
    assert "npm_config_cache" not in server["env"]


def test_optional_installer_uses_verified_sources():
    installer = (ROOT / "scripts" / "misc" / "install_optional_re_tools.ps1").read_text(
        encoding="utf-8"
    )

    assert "@jshookmcp/jshook@0.3.4" in installer
    assert "JSHookMCP runtime entry was not installed" in installer
    assert '"mitmproxy>=12,<13"' in installer
    assert "ilspycmd --tool-path $ilspyDir --version 9.1.0.7988" in installer
    assert "https://go.dev/dl/?mode=json" in installer
    assert "https://api.github.com/repos/mandiant/GoReSym/releases/latest" in installer
    assert "Go archive SHA256 mismatch" in installer
    assert '"(?i)^GoReSym.*windows.*\\.(exe|zip)$"' in installer
    assert "Expand-Archive -LiteralPath $download" in installer
    assert "function Invoke-InstallStep" in installer
    assert 'status = "failed"' in installer


def test_jshook_status_recommends_the_audited_installer():
    source = (
        ROOT
        / "tools"
        / "skills"
        / "mcp"
        / "ReverseLabToolsMCP"
        / "reverse_lab_tools_mcp.py"
    ).read_text(encoding="utf-8")

    assert "install_optional_re_tools.ps1 -JavaScript" in source
    assert '"install": f"npx -y {jshook_package}"' not in source


def test_codex_runner_template_registers_optional_mcp_servers_locally():
    source = (ROOT / "scripts" / "misc" / "setup_unattended_ctf_runner.py").read_text(
        encoding="utf-8"
    )

    assert "[mcp_servers.ghidra]" in source
    assert "[mcp_servers.jshook]" in source
    assert "@jshookmcp/jshook/dist/index.mjs" in source
    assert '"run", "--offline"' in source


def test_jshook_readme_uses_audited_pinned_package():
    readme = (
        ROOT / "tools" / "skills" / "mcp" / "JSHookLocal" / "README.md"
    ).read_text(encoding="utf-8")

    assert "@jshookmcp/jshook@0.3.4" in readme
    assert "dist/index.mjs" in readme
    assert "npx" in readme
    assert "git clone https://github.com/wuji1/jshook-reverse-tool.git" not in readme
