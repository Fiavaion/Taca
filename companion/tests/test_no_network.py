import ast
from pathlib import Path

PACKAGE = Path(__file__).parent.parent / "taca_companion"
FORBIDDEN = {
    "socket", "socketserver", "ssl", "http", "urllib", "ftplib", "smtplib", "poplib", "imaplib",
    "nntplib", "telnetlib", "xmlrpc", "asyncio", "select", "selectors", "wsgiref", "webbrowser",
    "requests", "urllib3", "websockets", "aiohttp", "_socket",
}
FORBIDDEN_POWERSHELL = ("System.Net", "Invoke-WebRequest", "Invoke-RestMethod", "WebClient", "TcpClient", "Start-BitsTransfer")


def imported_modules(source):
    for node in ast.walk(ast.parse(source)):
        if isinstance(node, ast.Import):
            for alias in node.names:
                yield alias.name
        elif isinstance(node, ast.ImportFrom) and node.module and node.level == 0:
            yield node.module
        elif isinstance(node, ast.Call) and getattr(node.func, "id", "") in ("__import__", "import_module"):
            yield "dynamic import"


def test_package_imports_no_network_module():
    sources = sorted(PACKAGE.glob("*.py"))
    assert sources
    for path in sources:
        for module in imported_modules(path.read_text(encoding="utf-8")):
            assert module.split(".")[0] not in FORBIDDEN | {"dynamic import"}, f"{path.name} imports {module}"


def test_speech_host_script_uses_no_network():
    script = (PACKAGE / "speech_host.ps1").read_text(encoding="utf-8")
    for word in FORBIDDEN_POWERSHELL:
        assert word not in script
