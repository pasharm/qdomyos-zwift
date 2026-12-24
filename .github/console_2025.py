# Windows Server 2025 (build 26100) only: does a start of QZ make a console window, and does the output get out?
# python console_2025.py <folder with qdomyos-zwift.exe> <name> <expected: old|new>
# "old" is a build without the manifest: the control, it has to show the console window.
import ctypes
import os
import subprocess
import sys
import time
import traceback
from ctypes import wintypes
from pathlib import Path

k, u = ctypes.WinDLL("kernel32", use_last_error=True), ctypes.WinDLL("user32")
u.GetClassNameW.argtypes = [wintypes.HWND, wintypes.LPWSTR, ctypes.c_int]
u.IsWindowVisible.argtypes = [wintypes.HWND]
k.CreateFileW.restype = wintypes.HANDLE
k.CreateFileW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD, ctypes.c_void_p, wintypes.DWORD,
                          wintypes.DWORD, wintypes.HANDLE]
k.ReadConsoleOutputCharacterW.argtypes = [wintypes.HANDLE, wintypes.LPWSTR, wintypes.DWORD, wintypes._COORD,
                                          ctypes.POINTER(wintypes.DWORD)]
k.CloseHandle.argtypes = [wintypes.HANDLE]
PROC = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)


def console_windows():
    found = set()

    def one(hwnd, _):
        name = ctypes.create_unicode_buffer(64)
        u.GetClassNameW(hwnd, name, 64)
        if name.value in ("ConsoleWindowClass", "CASCADIA_HOSTING_WINDOW_CLASS") and u.IsWindowVisible(hwnd):
            found.add(hwnd)
        return True

    u.EnumWindows(PROC(one), 0)
    return found


def forget_streams():
    # Windows hands the pipes of the CI step on to the programs started below; Explorer has none to hand on. And
    # AttachConsole() leaves handles here that FreeConsole() has closed
    k.SetStdHandle.argtypes = [wintypes.DWORD, wintypes.HANDLE]
    for number in (-10, -11, -12):
        k.SetStdHandle(number & 0xFFFFFFFF, None)


class Execute(ctypes.Structure):  # SHELLEXECUTEINFOW
    _fields_ = [("cbSize", wintypes.DWORD), ("fMask", wintypes.ULONG), ("hwnd", wintypes.HWND),
                ("lpVerb", wintypes.LPCWSTR), ("lpFile", wintypes.LPCWSTR), ("lpParameters", wintypes.LPCWSTR),
                ("lpDirectory", wintypes.LPCWSTR), ("nShow", ctypes.c_int), ("hInstApp", wintypes.HINSTANCE),
                ("lpIDList", ctypes.c_void_p), ("lpClass", wintypes.LPCWSTR), ("hkeyClass", wintypes.HKEY),
                ("dwHotKey", wintypes.DWORD), ("hIcon", wintypes.HANDLE), ("hProcess", wintypes.HANDLE)]


class Double:
    """a double click in Explorer: ShellExecuteEx"""

    def __init__(self, exe, args, folder):
        info = Execute(cbSize=ctypes.sizeof(Execute), fMask=0x40 | 0x400, lpVerb="open", lpFile=exe,
                       lpParameters=" ".join(args), lpDirectory=folder, nShow=1)
        if not ctypes.WinDLL("shell32", use_last_error=True).ShellExecuteExW(ctypes.byref(info)):
            raise ctypes.WinError(ctypes.get_last_error())
        self.handle, self.returncode = info.hProcess, None
        k.GetProcessId.argtypes = [wintypes.HANDLE]
        self.pid = k.GetProcessId(self.handle)

    def poll(self):
        code = wintypes.DWORD()
        k.GetExitCodeProcess.argtypes = [wintypes.HANDLE, ctypes.POINTER(wintypes.DWORD)]
        k.GetExitCodeProcess(self.handle, ctypes.byref(code))
        self.returncode = None if code.value == 259 else code.value
        return self.returncode


def console_of(pid):
    """(has a console, processes in it, text on its screen); this process has no console of its own"""
    k.FreeConsole()
    if not k.AttachConsole(pid):
        return False, 0, "", ctypes.get_last_error()
    ids = (wintypes.DWORD * 16)()
    count = k.GetConsoleProcessList(ids, 16) - 1  # without this process
    h = k.CreateFileW("CONOUT$", 0xC0000000, 3, None, 3, 0, None)
    text, got = ctypes.create_unicode_buffer(8001), wintypes.DWORD()
    k.ReadConsoleOutputCharacterW(h, text, 8000, wintypes._COORD(0, 0), ctypes.byref(got))
    k.CloseHandle(h)
    k.FreeConsole()
    forget_streams()
    return True, count, " ".join(text[:got.value].split()), 0


def child(folder, name, kind):
    exe = str(Path(folder) / "qdomyos-zwift.exe")
    out = Path(os.environ["RUNNER_TEMP"]) / f"console-{name}"
    out.mkdir(exist_ok=True)
    log = open(out / "check.txt", "w", encoding="utf-8")
    failed = []

    def case(title, args, window, attached, screen=None, redirect=False, alive=True, flags=None, shell=False,
             least=1):
        forget_streams()
        before, seen = console_windows(), set()
        files = {}
        if redirect:
            files = {n: open(out / f"{title.replace(' ', '-')}.{n}", "wb") for n in ("stdout", "stderr")}
        cmd = f'cmd.exe /d /c ""{exe}" {" ".join(args)}"' if shell else [exe] + args
        # Start-Process with a redirected output asks for a new console, as ShellExecute does
        p = Double(exe, args, folder) if flags is None and not redirect else subprocess.Popen(
            cmd, cwd=folder, creationflags=0x10 if flags is None else flags, **files)
        end = time.monotonic() + 12
        while time.monotonic() < end:
            seen |= console_windows() - before
            time.sleep(0.001)
        running = p.poll() is None
        has, count, text, error = console_of(p.pid)
        written = 0
        if redirect:
            for f in files.values():
                f.close()
            written = os.path.getsize(files["stderr"].name)
        ok = running == alive and bool(seen) == window and has == attached and (not has or count >= least)
        if screen is not None:
            ok = ok and bool(text) == screen
        if redirect:
            ok = ok and written > 0
        if not ok:
            failed.append(title)
        print(f"check {name}: {title}: console windows seen {len(seen)}, console {has} (processes {count}, error "
              f"{error}), running {running}, exit {p.returncode}, screen {len(text)} chars [{text[:160]}], stderr file {written} "
              f"bytes: {'OK' if ok else '!! FAIL'}", file=log, flush=True)
        subprocess.run(["taskkill", "/f", "/t", "/pid", str(p.pid)], stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, creationflags=0x08000000)
        time.sleep(1)

    old = kind == "old"
    print(f"build {sys.getwindowsversion().build}, {exe}", file=log, flush=True)
    try:
        # "old" makes the window and closes it, all the rest is the same for both
        case("Explorer", [], window=old, attached=False)
        case("Explorer -no-gui", ["-no-gui"], window=True, attached=True, screen=True)
        case("Explorer -no-gui, no such profile", ["-no-gui", "-profile", "nosuch"], window=True, attached=True,
             screen=True)
        case("Explorer -noqml", ["-noqml"], window=True, attached=True)
        case("new console, output to files", [], window=True, attached=True, redirect=True)
        case("new console -no-gui, output to files", ["-no-gui"], window=True, attached=True, redirect=True)
        case("detached -no-gui", ["-no-gui"], window=False, attached=False, flags=0x8)
        case("no console window -no-gui", ["-no-gui"], window=False, attached=True, flags=0x08000000)
        case("cmd", [], window=True, attached=True, screen=True, flags=0x10, shell=True, least=2)
    except Exception:
        failed.append("the script itself")
        print("!!", traceback.format_exc(), file=log, flush=True)
    print("result:", "failed: " + ", ".join(failed) if failed else "all OK", file=log, flush=True)
    log.close()
    os._exit(1 if failed else 0)


if len(sys.argv) > 4:
    child(*sys.argv[1:4])
# Explorer has no console: neither has the process that starts QZ here
done = subprocess.run([sys.executable, __file__] + sys.argv[1:4] + ["child"], creationflags=0x8, timeout=600)
print((Path(os.environ["RUNNER_TEMP"]) / f"console-{sys.argv[2]}" / "check.txt").read_text(encoding="utf-8"))
sys.exit(done.returncode)
