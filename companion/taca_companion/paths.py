"""Where the bridge folder is."""

import ctypes
import sys
import uuid
from ctypes import wintypes
from pathlib import Path

GAME_SUBFOLDER = ("My Games", "FarmingSimulator2025", "modSettings", "FS25_Taca", "bridge")
FOLDERID_DOCUMENTS = uuid.UUID("FDD39AD0-238F-46AF-ADB4-6C85480369C7")


def documents_folder():
    """The player's Documents folder as Windows has it (it may be redirected, for example to OneDrive)."""
    if sys.platform == "win32":
        guid = (ctypes.c_ubyte * 16).from_buffer_copy(FOLDERID_DOCUMENTS.bytes_le)
        found = ctypes.c_wchar_p()
        shell32 = ctypes.WinDLL("shell32")
        shell32.SHGetKnownFolderPath.argtypes = [ctypes.c_void_p, wintypes.DWORD, wintypes.HANDLE, ctypes.POINTER(ctypes.c_wchar_p)]
        if shell32.SHGetKnownFolderPath(ctypes.byref(guid), 0, None, ctypes.byref(found)) == 0:
            path = found.value
            ctypes.WinDLL("ole32").CoTaskMemFree(ctypes.cast(found, ctypes.c_void_p))
            return Path(path)
    return Path.home() / "Documents"


def default_bridge_dir():
    return documents_folder().joinpath(*GAME_SUBFOLDER)
