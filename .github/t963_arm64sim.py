"""Test only (T-963). Turn the arm64 (device) slice of static libraries into arm64 iOS Simulator libraries.

usage: python3 t963_arm64sim.py <report file> <dir or .a> [<dir or .a> ...]

Qt 5.15.2 for iOS has an x86_64 simulator slice only, and the iOS 27 simulator runtimes run arm64 apps only. The
arm64 code of the device slice is the same code a simulator runs; the linker only refuses it because the object
files say "platform iOS". For every .a found (directories are searched recursively): lipo -thin arm64 (when the
library is fat), then in every Mach-O member:
  - LC_BUILD_VERSION: platform IOS (2) -> IOSSIMULATOR (7), minos raised to 14.0 (the first arm64 simulator);
  - LC_VERSION_MIN_IPHONEOS (16 bytes) -> LC_BUILD_VERSION (24 bytes): when the load commands have no 8 free
    bytes before the first data, every file offset in the object moves by 8 (as arm64-to-sim does);
then the archive is written back with the same members in the same order and xcrun ranlib rebuilds its symbol
table. A library without an arm64 slice is reported and left as it is. A member with an unknown load command
that holds a file offset is left as it is and reported (the link then shows it).
The report has one line per library and a "RESULT arm64sim: ..." summary line.
"""
import os
import struct
import subprocess
import sys

MH_MAGIC_64 = 0xFEEDFACF
LC_SEGMENT_64 = 0x19
LC_SYMTAB = 0x2
LC_DYSYMTAB = 0xB
LC_VERSION_MIN_IPHONEOS = 0x25
LC_BUILD_VERSION = 0x32
# linkedit_data_command: cmd, cmdsize, dataoff, datasize
LINKEDIT_DATA = {0x1D, 0x1E, 0x26, 0x29, 0x2B, 0x2E, 0x36, 0x80000033, 0x80000034}
# commands without file offsets that object files carry
NO_OFFSETS = {0x2D, LC_BUILD_VERSION, LC_VERSION_MIN_IPHONEOS, 0x24, 0x2F, 0x30, 0x1B}
PLATFORM_IOS = 2
PLATFORM_IOSSIMULATOR = 7
MIN_SIM = 14 << 16  # 14.0.0


class Skip(Exception):
    pass


def patch_object(data):
    """Returns (new bytes, what was done) for one Mach-O object; Skip when it cannot be patched."""
    if len(data) < 32 or struct.unpack_from("<I", data, 0)[0] != MH_MAGIC_64:
        raise Skip("not a 64-bit little-endian Mach-O")
    ncmds, sizeofcmds = struct.unpack_from("<II", data, 16)
    buf = bytearray(data)
    cmds = []  # (offset, cmd, cmdsize)
    off = 32
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<II", buf, off)
        if size < 8 or off + size > 32 + sizeofcmds:
            raise Skip("broken load command at %d" % off)
        cmds.append((off, cmd, size))
        off += size
    build = [c for c in cmds if c[1] == LC_BUILD_VERSION]
    vmin = [c for c in cmds if c[1] == LC_VERSION_MIN_IPHONEOS]
    if build:
        o = build[0][0]
        platform, minos = struct.unpack_from("<II", buf, o + 8)
        if platform == PLATFORM_IOSSIMULATOR:
            return bytes(buf), "already-sim"
        if platform != PLATFORM_IOS:
            raise Skip("platform %d" % platform)
        struct.pack_into("<II", buf, o + 8, PLATFORM_IOSSIMULATOR, max(minos, MIN_SIM))
        return bytes(buf), "build-version"
    if not vmin:
        return bytes(buf), "no-version"
    # LC_VERSION_MIN_IPHONEOS -> LC_BUILD_VERSION: 8 more bytes of load commands
    for _, cmd, _ in cmds:
        if cmd not in NO_OFFSETS and cmd not in LINKEDIT_DATA and cmd not in (LC_SEGMENT_64, LC_SYMTAB, LC_DYSYMTAB):
            raise Skip("unknown load command 0x%x" % cmd)
    lc_end = 32 + sizeofcmds
    offsets = []  # (position in buf, width) of every file offset
    for o, cmd, size in cmds:
        if cmd == LC_SEGMENT_64:
            offsets.append((o + 40, 8))  # fileoff
            nsects = struct.unpack_from("<I", buf, o + 64)[0]
            for i in range(nsects):
                s = o + 72 + 80 * i
                offsets.append((s + 48, 4))  # offset
                offsets.append((s + 56, 4))  # reloff
        elif cmd == LC_SYMTAB:
            offsets += [(o + 8, 4), (o + 16, 4)]
        elif cmd == LC_DYSYMTAB:
            offsets += [(o + p, 4) for p in (32, 40, 48, 56, 64, 72)]
        elif cmd in LINKEDIT_DATA:
            offsets.append((o + 8, 4))
    values = []
    for pos, width in offsets:
        values.append(struct.unpack_from("<Q" if width == 8 else "<I", buf, pos)[0])
    first_data = min([v for v in values if v > 0] + [len(buf)])
    if first_data < lc_end:
        raise Skip("data starts inside the load commands")
    shift = 0 if first_data - lc_end >= 8 else 8
    if shift:
        for (pos, width), v in zip(offsets, values):
            if v > 0:
                struct.pack_into("<Q" if width == 8 else "<I", buf, pos, v + shift)
    o, _, _ = vmin[0]
    version, sdk = struct.unpack_from("<II", buf, o + 8)
    new_cmd = struct.pack("<IIIIII", LC_BUILD_VERSION, 24, PLATFORM_IOSSIMULATOR, max(version, MIN_SIM), sdk, 0)
    head = bytearray(bytes(buf[:o]) + new_cmd + bytes(buf[o + 16:lc_end]))
    struct.pack_into("<I", head, 20, sizeofcmds + 8)
    rest = bytes(buf[lc_end:])
    if shift:
        out = bytes(head) + rest
    else:
        out = bytes(head) + rest[8:]  # the 8 free bytes after the load commands take the growth
    return out, "version-min" + ("-shift" if shift else "")


def read_ar(data):
    """Members of a BSD/SysV ar archive: list of (header name field, long name or None, body)."""
    if not data.startswith(b"!<arch>\n"):
        raise Skip("not an ar archive")
    pos = 8
    members = []
    while pos + 60 <= len(data):
        hdr = data[pos:pos + 60]
        name = hdr[:16].decode("ascii", "replace").rstrip()
        size = int(hdr[48:58].decode().strip())
        body = data[pos + 60:pos + 60 + size]
        long_name = None
        if name.startswith("#1/"):
            n = int(name[3:])
            long_name = body[:n]
            body = body[n:]
        members.append((hdr, long_name, body))
        pos += 60 + size
        if pos % 2:
            pos += 1
    return members


def write_ar(members):
    out = bytearray(b"!<arch>\n")
    for hdr, long_name, body in members:
        payload = (long_name or b"") + body
        size = ("%-10d" % len(payload)).encode()
        out += hdr[:48] + size + hdr[58:60] + payload
        if len(payload) % 2:
            out += b"\n"
    return bytes(out)


def archs(path):
    r = subprocess.run(["lipo", "-archs", path], capture_output=True, text=True)
    if r.returncode != 0:
        raise Skip("lipo -archs failed: " + r.stderr.strip()[-200:])
    return r.stdout.split()


def convert(path, report):
    a = archs(path)
    if "arm64" not in a:
        report.append("NO-ARM64 %s archs=%s" % (path, ",".join(a) or "?"))
        return "no-arm64"
    with open(path, "rb") as f:
        fat = f.read(4) in (b"\xca\xfe\xba\xbe", b"\xca\xfe\xba\xbf")
    if fat:  # also a fat file with the arm64 slice alone
        subprocess.run(["lipo", path, "-thin", "arm64", "-output", path + ".arm64"], check=True)
        os.replace(path + ".arm64", path)
    with open(path, "rb") as f:
        members = read_ar(f.read())
    counts = {}
    skipped = []
    new = []
    for hdr, long_name, body in members:
        name = (long_name or hdr[:16]).rstrip(b"\0 ").decode("ascii", "replace")
        if name.startswith("__.SYMDEF"):
            continue  # ranlib writes it again
        try:
            body2, how = patch_object(body)
        except Skip as e:
            body2, how = body, "skip"
            skipped.append("%s (%s)" % (name, e))
        counts[how] = counts.get(how, 0) + 1
        new.append((hdr, long_name, body2))
    with open(path, "wb") as f:
        f.write(write_ar(new))
    r = subprocess.run(["xcrun", "ranlib", path], capture_output=True, text=True)
    line = "OK %s archs=%s %s" % (path, ",".join(a), " ".join("%s=%d" % kv for kv in sorted(counts.items())))
    if r.returncode != 0:
        line = "RANLIB-FAILED %s: %s" % (path, r.stderr.strip()[-300:])
    report.append(line)
    for s in skipped[:5]:
        report.append("  skipped member: " + s)
    if r.returncode != 0:
        return "ranlib-failed"
    return "skipped-members" if skipped else "ok"


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    report_path = sys.argv[1]
    libs = []
    for arg in sys.argv[2:]:
        if os.path.isdir(arg):
            for root, _, files in os.walk(arg):
                libs += [os.path.join(root, n) for n in files if n.endswith(".a")]
        else:
            libs.append(arg)
    report = []
    totals = {}
    for lib in sorted(libs):
        try:
            how = convert(lib, report)
        except (Skip, ValueError, subprocess.CalledProcessError) as e:
            how = "failed"
            report.append("FAILED %s: %s" % (lib, e))
        totals[how] = totals.get(how, 0) + 1
    summary = "RESULT arm64sim: %d libraries: %s" % (
        len(libs), ", ".join("%s %d" % kv for kv in sorted(totals.items())))
    report.append(summary)
    with open(report_path, "w") as f:
        f.write("\n".join(report) + "\n")
    print("\n".join(r for r in report if not r.startswith("OK ")))
    sys.exit(0 if libs and set(totals) <= {"ok", "no-arm64"} else 1)


if __name__ == "__main__":
    main()
