"""What the package may load, as an allow-list of modules and Windows libraries.

It reads the source: a module, a library or a way of starting another program that is not
listed fails, and so do the plain ways of hiding one (a dynamic import, getattr with a name
worked out at run time, eval). It is a tripwire for network code added by mistake or in the
ordinary way, not a proof against code written to get past it. It does not watch the
program run: the speech host is a PowerShell script (checked below), and the hub client's
loopback-only rule is proved by tests/test_hub.py.
"""

import ast
import importlib.util
from pathlib import Path

PACKAGE = Path(__file__).parent.parent / "taca_companion"
ALLOWED = {
    "argparse", "array", "base64", "codecs", "collections", "ctypes", "ctypes.wintypes", "datetime", "difflib",
    "io", "json", "logging", "math", "os", "pathlib", "queue", "secrets", "sys", "threading", "time",
    "unicodedata", "uuid", "wave", "xml.etree.ElementTree",
}
# Each module that needs more than the common list, and only it.
EXTRA = {"hub.py": {"http.client"}, "speech.py": {"subprocess"}}
DLLS = {"kernel32", "shell32", "ole32", "winmm"}
DLL_LOADERS = {"WinDLL", "CDLL", "OleDLL", "PyDLL", "LibraryLoader"}
DLL_SHORTCUTS = {"windll", "cdll", "oledll", "pydll"}
FORBIDDEN_CALLS = {"__import__", "import_module", "eval", "exec", "compile", "system", "popen", "startfile"}
FORBIDDEN_NAMES = {"__builtins__", "builtins", "__loader__", "__spec__"}
FORBIDDEN_POWERSHELL = ("System.Net", "Invoke-WebRequest", "Invoke-RestMethod", "WebClient", "TcpClient", "Start-BitsTransfer")


def _is_module(name):
    try:
        return importlib.util.find_spec(name) is not None
    except (ImportError, ValueError):
        return False


def problems(source, allowed):
    """Every module import, DLL load or dynamic import in source that the allow-lists do not cover."""
    found = []
    for node in ast.walk(ast.parse(source)):
        if isinstance(node, ast.Import):
            found += [f"import {a.name}" for a in node.names if a.name not in allowed]
        elif isinstance(node, ast.ImportFrom) and node.level == 0:
            if node.module not in allowed:
                found.append(f"from {node.module}")
            found += [f"from {node.module} import {a.name}" for a in node.names
                      if _is_module(f"{node.module}.{a.name}") and f"{node.module}.{a.name}" not in allowed]
        elif isinstance(node, ast.Call):
            name = getattr(node.func, "id", None) or getattr(node.func, "attr", None) or ""
            first = node.args[0] if node.args else None
            if name in FORBIDDEN_CALLS or name.startswith(("spawn", "exec")):
                found.append(f"call {name}")
            elif name in DLL_LOADERS or name.startswith("LoadLibrary"):
                if not (isinstance(first, ast.Constant) and first.value in DLLS):
                    found.append(f"{name}({ast.unparse(first) if first else ''})")
            elif name in ("getattr", "setattr", "vars"):
                # only with the attribute spelt out, and then it is checked like any other name
                second = node.args[1] if len(node.args) > 1 else None
                if name == "vars" or not (isinstance(second, ast.Constant) and isinstance(second.value, str)):
                    found.append(f"{name} with a name worked out at run time")
                elif second.value in DLL_LOADERS | DLL_SHORTCUTS | FORBIDDEN_CALLS or second.value.startswith(
                        ("LoadLibrary", "spawn", "exec", "__")):
                    found.append(f"{name}(..., {second.value!r})")
        elif isinstance(node, ast.Attribute) and node.attr in DLL_SHORTCUTS:
            found.append(f"ctypes.{node.attr}")
        elif isinstance(node, ast.Name) and node.id in FORBIDDEN_NAMES:
            found.append(f"name {node.id}")
    return found


def test_package_loads_only_allowed_modules_and_dlls():
    sources = sorted(PACKAGE.glob("*.py"))
    assert len(sources) > 10
    for path in sources:
        found = problems(path.read_text(encoding="utf-8"), ALLOWED | EXTRA.get(path.name, set()))
        assert found == [], f"{path.name}: {found}"


def test_the_checker_catches_the_ways_round_an_import_list():
    sneaky = [
        "import socket", "import multiprocessing.connection", "from multiprocessing import connection",
        "import importlib; importlib.import_module('socket')", "__import__('socket')",
        "import ctypes; ctypes.WinDLL('ws2_32')", "import ctypes; ctypes.windll.ws2_32",
        "import ctypes; ctypes.CDLL(name)", "from urllib import request", "import http.client",
        "from ctypes import util", "exec('import socket')",
        "import ctypes; getattr(ctypes, 'WinDLL')('ws2_32')", "import ctypes; getattr(ctypes, name)('ws2_32')",
        "import ctypes; ctypes.WinDLL('kernel32').LoadLibraryW('ws2_32')",
        "import os; os.system('curl http://example.com')", "import os; os.popen('curl http://example.com')",
        "import os; os.startfile('x.exe')", "import os; os.spawnl(0, 'curl')", "import os; os.execv('curl', [])",
        "getattr(__builtins__, '__imp' + 'ort__')('socket')", "__builtins__['__import__']('socket')",
        "import sys; vars(sys)['modules']",
    ]
    for source in sneaky:
        assert problems(source, ALLOWED), source
    assert problems("import ctypes; ctypes.WinDLL('winmm')", ALLOWED) == []
    assert problems("import http.client", ALLOWED | EXTRA["hub.py"]) == []


def test_only_the_hub_client_may_use_http():
    users = [p.name for p in PACKAGE.glob("*.py") if "import http" in p.read_text(encoding="utf-8")]
    assert users == ["hub.py"]


def test_speech_host_script_uses_no_network():
    script = (PACKAGE / "speech_host.ps1").read_text(encoding="utf-8")
    for word in FORBIDDEN_POWERSHELL:
        assert word not in script
