# Many starts of the real QZ on Windows: does it crash at the start, with and without a saved place of the window?
# python window_state_series.py <offscreen|windows> <starts of each exe, 0 = no limit> <minutes> <name>=<folder> [...]
# The folders hold qdomyos-zwift.exe and its .pdb. The exes take turns, so all of them get the same conditions.
# Needs: pip install minidump; the names of the functions come from dbghelp.dll and the .pdb.
# Out: %RUNNER_TEMP%/series-<platform>: summary.md, starts.jsonl, dumps/, logs of the starts that failed.
# The first exe is the one under test, the second is the control.
# Exit code: 0 - the first exe fails nowhere the control does not; 1 - it does; 2 - the series itself is no good
# (the lines with !! in summary.md).
import ctypes
import ctypes.wintypes as w
import json
import logging
import os
import shutil
import statistics
import subprocess
import sys
import time
import winreg
from collections import Counter
from pathlib import Path

EXE = "qdomyos-zwift.exe"
ROOT = r"Software\Roberto Viola"
SIGN = b"homeform constructor events linked"  # written after the window was made and shown (homeform.cpp)
AT_ONCE = 3
WAIT_SIGN, STAY, WAIT_CLOSE = 90, 1.0, 20
FLAGS = 0x10  # CREATE_NEW_CONSOLE, as a double click in Explorer
PLACE = (200, 150, 700, 500)
KNOWN = "resolver.cpp"  # T-1187: a crash of master in the search for DirCon trainers
BUILDS = "control: master 794e06537; the branch is on master f5dcb5863"
DBGHELP = [r"C:\Program Files (x86)\Windows Kits\10\Debuggers\x64\dbghelp.dll", r"C:\Windows\System32\dbghelp.dll"]
VICTIM = "DirconDiscovery::stopDiscovery"  # called with a wrong "this" for the crash on purpose

PROFILE = {"log_debug": "true", "app_language": "en", "bluetooth_lastdevice_name": "Fake",
           "virtual_device_enabled": "false", "filter_device": "TESTNONE", "fakedevice_treadmill": "true",
           "heart_rate_belt_name": "Disabled", "ui_modern": "false"}


def set_profile():
    key = winreg.CreateKeyEx(winreg.HKEY_CURRENT_USER, ROOT + r"\qDomyos-Zwift", 0, winreg.KEY_SET_VALUE)
    for name, value in PROFILE.items():
        winreg.SetValueEx(key, name, 0, winreg.REG_SZ, value)


def set_state(saved):
    path = ROOT + r"\qDomyos-Zwift-window"
    if not saved:
        try:
            winreg.DeleteKey(winreg.HKEY_CURRENT_USER, path)
        except FileNotFoundError:
            pass
        return
    key = winreg.CreateKeyEx(winreg.HKEY_CURRENT_USER, path, 0, winreg.KEY_SET_VALUE)
    winreg.SetValueEx(key, "geometry", 0, winreg.REG_SZ, "@Rect(%d %d %d %d)" % PLACE)
    winreg.SetValueEx(key, "titleHeight", 0, winreg.REG_DWORD, 31)
    winreg.SetValueEx(key, "maximized", 0, winreg.REG_SZ, "false")


def set_dumps(folder):
    wer = r"SOFTWARE\Microsoft\Windows\Windows Error Reporting"
    key = winreg.CreateKeyEx(winreg.HKEY_LOCAL_MACHINE, wer, 0, winreg.KEY_SET_VALUE | winreg.KEY_WOW64_64KEY)
    winreg.SetValueEx(key, "DontShowUI", 0, winreg.REG_DWORD, 1)
    winreg.SetValueEx(key, "Disabled", 0, winreg.REG_DWORD, 0)
    key = winreg.CreateKeyEx(winreg.HKEY_LOCAL_MACHINE, wer + r"\LocalDumps" + "\\" + EXE, 0,
                             winreg.KEY_SET_VALUE | winreg.KEY_WOW64_64KEY)
    winreg.SetValueEx(key, "DumpFolder", 0, winreg.REG_EXPAND_SZ, str(folder))
    winreg.SetValueEx(key, "DumpCount", 0, winreg.REG_DWORD, 200)
    winreg.SetValueEx(key, "DumpType", 0, winreg.REG_DWORD, 1)


# --- windows of a process


def user32():
    u = ctypes.WinDLL("user32")
    for name in ("GetWindowThreadProcessId", "IsWindowVisible", "IsZoomed", "GetClientRect", "ClientToScreen",
                 "PostMessageW", "GetClassNameW", "GetWindowTextW"):
        getattr(u, name).argtypes = None
    return u


def windows(pid):
    """[(handle, class, title, (x, y, width, height) without the frame, maximized)] of the visible windows"""
    u, found = user32(), []

    def each(h, _):
        h = w.HWND(h)
        p, cls, title = w.DWORD(), ctypes.create_unicode_buffer(100), ctypes.create_unicode_buffer(300)
        u.GetWindowThreadProcessId(h, ctypes.byref(p))
        if p.value == pid and u.IsWindowVisible(h):
            u.GetClassNameW(h, cls, 100)
            u.GetWindowTextW(h, title, 300)
            r, at = w.RECT(), w.POINT()
            u.GetClientRect(h, ctypes.byref(r))
            u.ClientToScreen(h, ctypes.byref(at))
            found.append((h, cls.value, title.value, (at.x, at.y, r.right, r.bottom), bool(u.IsZoomed(h))))
        return True

    u.EnumWindows(ctypes.WINFUNCTYPE(ctypes.c_bool, w.HWND, w.LPARAM)(each), 0)
    return found


# --- one start


class Start:
    def __init__(self, name, folder, saved, platform, work, number):
        self.cwd = Path(work) / ("%s-%05d" % (name, number))
        self.cwd.mkdir(parents=True)
        self.platform, self.folder = platform, str(folder)
        self.info = {"exe": name, "saved": saved, "number": number, "result": None, "code": None, "sign": None}
        env = dict(os.environ, QT_QPA_PLATFORM=platform)
        if platform == "offscreen":
            env["QT_QUICK_BACKEND"] = "software"  # there is no OpenGL without a screen
        else:
            env["QT_OPENGL"] = "software"
        self.err = open(self.cwd / "stderr.txt", "wb")
        self.t0 = time.monotonic()
        self.p = subprocess.Popen([str(Path(folder) / EXE)], cwd=self.cwd, env=env, stdin=subprocess.DEVNULL,
                                  stdout=self.err, stderr=self.err, creationflags=FLAGS)
        self.info["pid"] = self.p.pid
        self.closing = None

    def signed(self):
        for f in list(self.cwd.glob("debug-*.log")) + [self.cwd / "stderr.txt"]:
            if SIGN in f.read_bytes():
                return True
        return False

    def end(self, result):
        self.info["result"] = result
        self.err.close()

    def step(self):
        """one look at the process; True when this start is over"""
        i, code, now = self.info, self.p.poll(), time.monotonic() - self.t0
        if code is not None:
            i["code"] = "0x%08x" % (code & 0xFFFFFFFF)
            i["seconds"] = round(now, 1)
            if i["sign"] is None and self.signed():
                i["sign"] = round(now, 1)
            when = "at the exit" if self.closing is not None else \
                "before the sign" if i["sign"] is None else "after the sign"
            if (code & 0xFFFFFFFF) >> 28 in (0xC, 0x8):  # an exception, as 0xc0000005 or 0x80000003
                self.end("crash " + when)
            else:
                self.end("ok" if self.closing is not None and code == 0 else "ended " + when)
            return True
        if i["sign"] is None:
            if self.signed():
                i["sign"] = round(now, 1)
            elif now > WAIT_SIGN:
                return self.give_up("no sign of the start")
            return False
        if self.closing is None:
            if now < i["sign"] + STAY:
                return False
            if self.platform == "offscreen":  # there is no window to close
                self.p.kill()
                self.p.wait(20)
                self.end("ok")
                return True
            mine = windows(i["pid"])
            for h, cls, title, place, zoomed in mine:
                if cls.startswith("Qt") and title.startswith("qDomyos"):
                    i["rect"], i["maximized"] = place, zoomed
            for h, cls, *_ in mine:
                if cls.startswith("Qt"):
                    user32().PostMessageW(h, 0x10, 0, 0)  # WM_CLOSE
            self.closing = now
        elif now > self.closing + WAIT_CLOSE:
            return self.give_up("did not close")
        return False

    def give_up(self, result):
        self.info["windows"] = [x[1:4] for x in windows(self.info["pid"])]  # an assertion of the debug runtime
        self.p.kill()
        self.p.wait(20)
        self.end(result)
        return True


def batch(starts):
    left = list(starts)
    while left:
        left = [s for s in left if not s.step()]
        time.sleep(0.1)


# --- where it crashed


class Sym(ctypes.Structure):
    _fields_ = [("SizeOfStruct", w.ULONG), ("TypeIndex", w.ULONG), ("Reserved", ctypes.c_uint64 * 2),
                ("Index", w.ULONG), ("Size", w.ULONG), ("ModBase", ctypes.c_uint64), ("Flags", w.ULONG),
                ("Value", ctypes.c_uint64), ("Address", ctypes.c_uint64), ("Register", w.ULONG), ("Scope", w.ULONG),
                ("Tag", w.ULONG), ("NameLen", w.ULONG), ("MaxNameLen", w.ULONG), ("Name", ctypes.c_char * 2000)]


class Line(ctypes.Structure):
    _fields_ = [("SizeOfStruct", w.DWORD), ("Key", ctypes.c_void_p), ("LineNumber", w.DWORD),
                ("FileName", ctypes.c_char_p), ("Address", ctypes.c_uint64)]


class Names:
    """functions and lines of the modules of one dump"""
    count = 0

    def __init__(self, modules, folder):
        self.modules, self.d = modules, None
        library = next((x for x in DBGHELP if os.path.exists(x)), None)
        if not library:
            return
        d, vp, u64 = ctypes.WinDLL(library), ctypes.c_void_p, ctypes.c_uint64
        d.SymInitializeW.argtypes = [vp, w.LPCWSTR, w.BOOL]
        d.SymLoadModuleExW.restype = u64
        d.SymLoadModuleExW.argtypes = [vp, vp, w.LPCWSTR, w.LPCWSTR, u64, w.DWORD, vp, w.DWORD]
        d.SymFromAddr.argtypes = d.SymGetLineFromAddr64.argtypes = [vp, u64, vp, vp]
        d.SymCleanup.argtypes = [vp]
        d.SymFromName.argtypes = [vp, ctypes.c_char_p, vp]
        Names.count += 1
        self.d, self.h = d, vp(0x1000 + Names.count)
        d.SymSetOptions(0x2 | 0x10)
        d.SymInitializeW(self.h, folder, False)
        for base, size, name in modules:
            path = os.path.join(folder, name)
            if os.path.exists(path):
                d.SymLoadModuleExW(self.h, None, path, None, base, size, None, 0)

    def of(self, address):
        module = next((m for m in self.modules if m[0] <= address < m[0] + m[1]), None)
        if not module:
            return None
        text = "%s+0x%x" % (module[2], address - module[0])
        if not self.d:
            return text
        s, away, line, column = Sym(), ctypes.c_uint64(), Line(), w.DWORD()
        s.SizeOfStruct, s.MaxNameLen, line.SizeOfStruct = 88, 1999, ctypes.sizeof(Line)
        if self.d.SymFromAddr(self.h, address, ctypes.byref(away), ctypes.byref(s)):
            text += " " + s.Name.decode(errors="replace")
        if self.d.SymGetLineFromAddr64(self.h, address, ctypes.byref(column), ctypes.byref(line)):
            text += " [%s:%d]" % (os.path.basename(line.FileName.decode(errors="replace")), line.LineNumber)
        return text

    def address(self, name):
        s = Sym()
        s.SizeOfStruct, s.MaxNameLen = 88, 1999
        return s.Address if self.d and self.d.SymFromName(self.h, name.encode(), ctypes.byref(s)) else 0

    def close(self):
        if self.d:
            self.d.SymCleanup(self.h)


def analyse(dump, folder, frames=25):
    """{code, address, place, stack}: stack is every return address of QZ and Qt found on the stack, not all are calls"""
    from minidump.minidumpfile import MinidumpFile
    from minidump.streams.ContextStream import CONTEXT
    logging.disable(logging.CRITICAL)  # it logs an error for the environment of every dump, not needed here
    mf = MinidumpFile.parse(str(dump))
    try:
        names = Names([(m.baseaddress, m.size, os.path.basename(m.name)) for m in mf.modules.modules], folder)
        first = mf.exception.exception_records[0]
        record = first.ExceptionRecord
        # the registers at the crash; those in the list of threads are from inside the handler of the crash
        mf.file_handle.seek(first.ThreadContext.Rva)
        context = CONTEXT.parse(mf.file_handle)
        out = {"code": "0x%08x" % (record.ExceptionCode_raw & 0xFFFFFFFF), "address": hex(record.ExceptionAddress),
               "place": names.of(record.ExceptionAddress) or "no module", "stack": []}
        reader, sp = mf.get_reader(), context.Rsp
        for n in range(8000):
            try:
                value = int.from_bytes(reader.read(sp + 8 * n, 8), "little")
            except Exception:
                break
            name = names.of(value)
            if name and (name.startswith("qdomyos") or name.startswith("Qt5")):
                out["stack"].append(name)
                if len(out["stack"]) == frames:
                    break
        names.close()
        return out
    finally:
        mf.file_handle.close()


def explain(info, folder, dumps):
    for _ in range(20):  # Windows may still be writing it
        dump = next(iter(Path(dumps).glob("*.%d.dmp" % info["pid"])), None)
        if dump and dump.stat().st_size:
            break
        time.sleep(0.5)
    else:
        info["place"] = "no dump"
        return
    info["dump"] = dump.name
    try:
        found = analyse(dump, folder)
        info["crash"], info["place"] = found, found["place"]
        info["known"] = KNOWN in found["place"]
    except Exception as e:
        info["place"] = "dump not read: %r" % e


# --- the series


def exe_base(pid):
    """where the exe is loaded in a running process: its first module"""
    class Module(ctypes.Structure):  # MODULEENTRY32W
        _fields_ = [("dwSize", w.DWORD), ("id", w.DWORD), ("pid", w.DWORD), ("g", w.DWORD), ("p", w.DWORD),
                    ("base", ctypes.c_void_p), ("size", w.DWORD), ("handle", ctypes.c_void_p),
                    ("name", ctypes.c_wchar * 256), ("path", ctypes.c_wchar * 260)]
    k = ctypes.WinDLL("kernel32", use_last_error=True)
    k.CreateToolhelp32Snapshot.restype = ctypes.c_void_p
    k.Module32FirstW.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
    k.CloseHandle.argtypes = [ctypes.c_void_p]
    snapshot, m = k.CreateToolhelp32Snapshot(0x8, pid), Module()
    m.dwSize = ctypes.sizeof(m)
    found = k.Module32FirstW(snapshot, ctypes.byref(m))
    k.CloseHandle(snapshot)
    return m.base if found and m.name.lower() == EXE.lower() else 0


def victim(folder):
    """the place of VICTIM from the start of the exe, 0 when the .pdb does not tell"""
    names = Names([(0x140000000, 0, EXE)], folder)
    address = names.address(VICTIM)
    names.close()
    return address - 0x140000000 if address else 0


def canary(name, folder, platform, work, dumps):
    """crash one QZ on purpose, in a function of QZ: is it counted, is there a dump, does it give the function?"""
    offset = victim(folder)
    s = Start(name, folder, False, platform, work, 0)
    while s.info["sign"] is None:
        if s.step():
            return s.info, "the first start gave no sign: " + s.info["result"]
        time.sleep(0.1)
    k = ctypes.WinDLL("kernel32", use_last_error=True)
    k.CreateRemoteThread.restype = w.HANDLE
    k.CreateRemoteThread.argtypes = [w.HANDLE, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_void_p,
                                     w.DWORD, ctypes.c_void_p]
    base = exe_base(s.info["pid"])
    if not offset or not base:
        s.give_up("canary")
        return s.info, "no address of %s: offset %#x, exe at %#x" % (VICTIM, offset, base)
    if not k.CreateRemoteThread(int(s.p._handle), None, 0, base + offset, 0x10, 0, None):
        s.give_up("canary")
        return s.info, "CreateRemoteThread: error %d" % ctypes.get_last_error()
    try:
        s.p.wait(60)
    except subprocess.TimeoutExpired:
        s.give_up("canary")
        return s.info, "the crash on purpose did not end QZ"
    s.step()
    explain(s.info, folder, dumps)
    return s.info, canary_problem(s.info)


def canary_problem(info):
    if not info["result"].startswith("crash") or info["code"] != "0xc0000005":
        return "a crash on purpose was not seen as one: %s, %s" % (info["result"], info["code"])
    if "crash" not in info:
        return "a crash on purpose: " + info["place"]
    if not any(VICTIM in x for x in [info["place"]] + info["crash"]["stack"]):
        return "the dump of a crash on purpose does not name " + VICTIM
    return None


def where(info):
    """what went wrong and where, the same text for the same place of two builds"""
    if not info["result"].startswith("crash"):
        return "%s, code %s, windows %s" % (info["result"], info["code"], info.get("windows", []))
    place = info.get("place", "no dump")
    head, space, name = place.partition(" ")
    # With a .pdb: the function and the file; addresses and line numbers differ between the builds. Without one (Qt, Windows)
    # the name is only the nearest exported function: the address stays, those files are the same in both builds.
    if space and "+0x" in head and name.endswith("]") and ":" in name:
        place = head[:head.index("+0x")] + " " + name[:name.rindex(":")] + "]"
    return "crash %s in %s" % (info["code"], place)


def only_in_first(names, starts):
    """places of the first exe the control does not have; a crash without a place cannot be compared, so it counts"""
    bad = [s for s in starts if s["result"] != "ok"]
    control = {where(s) for s in bad if s["exe"] != names[0]}
    return sorted({where(s) for s in bad if s["exe"] == names[0] and not s.get("known") and
                   (where(s) not in control or (s["result"].startswith("crash") and "crash" not in s))})


def summary(platform, names, starts, problems, minutes):
    out = ["# %s: %d starts in %.0f min, %d at once" % (platform, len(starts), minutes, AT_ONCE), ""]
    out += [BUILDS, ""] + ["!! " + p for p in problems] + [""] * bool(problems)
    out += ["| exe | window state | starts | ok | crashes | of them known (T-1187) | ended by itself | stuck | "
            "sign after, median s |", "| --- | --- | --- | --- | --- | --- | --- | --- | --- |"]
    for name in names:
        for saved in (True, False):
            mine = [s for s in starts if s["exe"] == name and s["saved"] == saved]
            bad = [s for s in mine if s["result"].startswith("crash")]
            ok, ended = (sum(s["result"].startswith(x) for s in mine) for x in ("ok", "ended"))
            signs = [s["sign"] for s in mine if s["sign"] is not None]
            out.append("| %s | %s | %d | %d | %d | %d | %d | %d | %s |" % (
                name, "saved" if saved else "none", len(mine), ok, len(bad), sum(bool(s.get("known")) for s in bad),
                ended, len(mine) - ok - len(bad) - ended, "%.1f" % statistics.median(signs) if signs else "-"))
    out += ["", "## What did not go well", ""]
    count = Counter((where(s), s["exe"]) for s in starts if s["result"] != "ok")
    alone = only_in_first(names, starts)
    if count:
        out += ["| what and where | " + " | ".join(names) + " | |", "| --- |" + " --- |" * (len(names) + 1)]
        for x in sorted({x for x, _ in count}, key=lambda x: (x not in alone, x)):
            out.append("| %s | %s | %s |" % (x.replace("|", "/"), " | ".join(str(count[x, n]) for n in names),
                                             "**only in " + names[0] + "**" if x in alone else ""))
    else:
        out.append("nothing")
    for s in starts:
        if "crash" in s:
            out += ["", "%s %s, %s (%s):" % (s["exe"], s["number"], s["result"], s["dump"]), "```", *s["crash"]["stack"], "```"]
    if platform == "windows":
        out += ["", "## Place of the window at the start (saved: %s)" % (PLACE,), ""]
        places = Counter((s["exe"], s["saved"], str(tuple(s["rect"])), s["maximized"]) for s in starts
                         if s["result"] == "ok" and "maximized" in s)
        out += ["- %d x %s, saved %s: %s, maximized %s" % (n, *x) for x, n in places.most_common()] or ["none seen"]
    return "\n".join(out) + "\n"


def main(argv):
    platform, limit, minutes = argv[0], int(argv[1]), float(argv[2])
    exes = [(x[:x.index("=")], os.path.abspath(x[x.index("=") + 1:])) for x in argv[3:]]
    for name, folder in exes:
        plugin = "platforms/q%sd.dll" % platform
        for file in (EXE, plugin):
            if not os.path.exists(os.path.join(folder, file)):
                print("!! no", file, "in", folder)
                return 2
    out = Path(os.environ["RUNNER_TEMP"]) / ("series-" + platform)
    dumps, work = out / "dumps", Path(os.environ["RUNNER_TEMP"]) / ("work-" + platform)
    dumps.mkdir(parents=True)
    set_dumps(dumps)
    set_profile()
    set_state(False)
    problems, starts, t0 = [], [], time.monotonic()
    info, problem = canary(*exes[0], platform, work, dumps)
    print("canary:", json.dumps(info), problem or "OK", flush=True)
    if problem:
        problems.append(problem)
        shutil.copytree(work, out / "canary", dirs_exist_ok=True)
    with open(out / "starts.jsonl", "w", encoding="utf-8") as log:
        log.write(json.dumps(info) + "\n")
        number, turn = 0, 0
        # a series that cannot start QZ is of no use, however long
        while not (problem and info["sign"] is None):
            if time.monotonic() - t0 > minutes * 60 or (limit and number >= limit * len(exes)):
                break
            name, folder = exes[turn % len(exes)]
            saved = turn // len(exes) % 2 == 0
            turn += 1
            set_state(saved)
            many = min(AT_ONCE, limit * len(exes) - number) if limit else AT_ONCE
            now = [Start(name, folder, saved, platform, work, number + 1 + i) for i in range(many)]
            number += many
            batch(now)
            for s in now:
                if s.info["result"].startswith("crash"):
                    explain(s.info, folder, dumps)
                starts.append(s.info)
                log.write(json.dumps(s.info) + "\n")
                if s.info["result"] != "ok":
                    print(json.dumps(s.info), flush=True)
                    shutil.copytree(s.cwd, out / "failed" / s.cwd.name)
                shutil.rmtree(s.cwd, ignore_errors=True)
            log.flush()
            if turn % 10 == 0:
                print("%d starts, %.0f min, %s" % (number, (time.monotonic() - t0) / 60,
                                                    dict(Counter(s["result"] for s in starts))), flush=True)
    for name, _ in exes:
        done = sum(s["exe"] == name for s in starts)
        if done < limit:
            problems.append("%s: only %d starts of %d" % (name, done, limit))
        if not any(s["exe"] == name and s["result"] == "ok" for s in starts):
            problems.append("no good start of " + name)
    text = summary(platform, [n for n, _ in exes], starts, problems, (time.monotonic() - t0) / 60)
    (out / "summary.md").write_text(text, encoding="utf-8")
    print(text)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as f:
            f.write(text)
    if problems:
        return 2
    return int(bool(only_in_first([n for n, _ in exes], starts)))


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    sys.exit(main(sys.argv[1:]))
