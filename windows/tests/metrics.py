"""Windows-Messwerte für die plattformübergreifenden Desktop-Tests."""

import ctypes
from ctypes import wintypes


def usage(pid):
    kernel = ctypes.windll.kernel32
    kernel.OpenProcess.restype = wintypes.HANDLE
    handle = wintypes.HANDLE(kernel.OpenProcess(0x410, False, pid))
    handles = wintypes.DWORD()
    # PROCESS_MEMORY_COUNTERS (x64), WorkingSetSize an Offset 16.
    counters = (ctypes.c_size_t * 9)()
    try:
        if not kernel.GetProcessHandleCount(handle, ctypes.byref(handles)):
            raise ctypes.WinError()
        if not ctypes.windll.psapi.GetProcessMemoryInfo(handle, counters, ctypes.sizeof(counters)):
            raise ctypes.WinError()
        times = (ctypes.c_ulonglong * 4)()
        if not kernel.GetProcessTimes(handle, *(ctypes.byref(times, i * 8) for i in range(4))):
            raise ctypes.WinError()
        return dict(
            cpu=(times[2] + times[3]) / 10_000_000,
            handles=handles.value,
            mib=round(counters[2] / 1048576, 2),
        )
    finally:
        kernel.CloseHandle(handle)
