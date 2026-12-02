#!/usr/bin/env python3
"""Compare two fat static archives (libqios.a) object by object.

Usage: compare_qios.py <reference.a> <rebuilt.a> [--title TEXT] [--summary]

For each architecture slice the archive members are compared byte for byte.
For members that differ, the Mach-O sections, relocations and the symbol and
string tables are compared one by one, so the report says *where* two objects
differ (for example only __DWARF,__debug_str, or __TEXT,__text).
The archive member headers (mtime, uid, gid, mode) are reported separately:
they never match between two machines and do not change the code.
For an object whose __DWARF,__debug_info differs, the report also gets a diff of
`xcrun dwarfdump --debug-info` of both objects (on macOS): which DIE changed, its
DW_AT_name and DW_AT_decl_file. Where a debug info difference comes from is read
from that diff only - not from which objects differ (T-782, lesson 2: three line
numbers of UIKit declarations were taken for a line of qiosglobal.h).
Prints a Markdown report. Exit code: 0 when every member body matches,
1 otherwise.
"""
import difflib
import os
import shutil
import struct
import subprocess
import sys
import tempfile

CPU = {0x0100000C: "arm64", 0x01000007: "x86_64"}
SUMMARY = False  # --summary: one line per differing object instead of one per part


def fat_slices(data):
    magic = struct.unpack(">I", data[:4])[0]
    if magic != 0xCAFEBABE:
        return {"thin": data}
    count = struct.unpack(">I", data[4:8])[0]
    out = {}
    for i in range(count):
        cpu, _sub, off, size, _align = struct.unpack(">iiIII", data[8 + i * 20:28 + i * 20])
        out[CPU.get(cpu & 0xFFFFFFFF, hex(cpu))] = data[off:off + size]
    return out


def ar_members(blob):
    if blob[:8] != b"!<arch>\n":
        raise ValueError("not an ar archive")
    pos = 8
    members = []
    while pos + 60 <= len(blob):
        hdr = blob[pos:pos + 60]
        name = hdr[:16].decode().strip()
        size = int(hdr[48:58].decode().strip())
        body = blob[pos + 60:pos + 60 + size]
        if name.startswith("#1/"):
            name_len = int(name[3:])
            name = body[:name_len].rstrip(b"\0").decode()
            body = body[name_len:]
        meta = {
            "mtime": hdr[16:28].decode().strip(),
            "uid": hdr[28:34].decode().strip(),
            "gid": hdr[34:40].decode().strip(),
            "mode": hdr[40:48].decode().strip(),
        }
        members.append((name, meta, body))
        pos += 60 + size
        if pos % 2:
            pos += 1
    return members


def macho_parts(obj):
    """Split a 64-bit Mach-O object into named byte ranges."""
    parts = {}
    if len(obj) < 32 or struct.unpack("<I", obj[:4])[0] != 0xFEEDFACF:
        parts["<whole>"] = obj
        return parts
    ncmds, sizeofcmds = struct.unpack("<II", obj[16:24])
    parts["<load commands>"] = obj[32:32 + sizeofcmds]
    pos = 32
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack("<II", obj[pos:pos + 8])
        if cmd == 0x19:  # LC_SEGMENT_64
            nsects = struct.unpack("<I", obj[pos + 64:pos + 68])[0]
            sp = pos + 72
            for _s in range(nsects):
                sect = obj[sp:sp + 16].rstrip(b"\0").decode()
                seg = obj[sp + 16:sp + 32].rstrip(b"\0").decode()
                size = struct.unpack("<Q", obj[sp + 40:sp + 48])[0]
                offset, _align, reloff, nreloc, flags = struct.unpack("<IIIII", obj[sp + 48:sp + 68])
                key = seg + "," + sect
                zerofill = (flags & 0xFF) in (0x1, 0xC, 0x12)
                parts[key] = b"" if zerofill else obj[offset:offset + size]
                if nreloc:
                    parts[key + " relocs"] = obj[reloff:reloff + nreloc * 8]
                sp += 80
        elif cmd == 0x2:  # LC_SYMTAB
            symoff, nsyms, stroff, strsize = struct.unpack("<IIII", obj[pos + 8:pos + 24])
            parts["<symbols>"] = obj[symoff:symoff + nsyms * 16]
            parts["<strings>"] = obj[stroff:stroff + strsize]
        pos += cmdsize
    return parts


def symbol_names(obj):
    """(defined external names, undefined names) of a 64-bit Mach-O object."""
    defined, undefined = set(), set()
    if len(obj) < 32 or struct.unpack("<I", obj[:4])[0] != 0xFEEDFACF:
        return defined, undefined
    ncmds = struct.unpack("<I", obj[16:20])[0]
    pos = 32
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack("<II", obj[pos:pos + 8])
        if cmd == 0x2:  # LC_SYMTAB
            symoff, nsyms, stroff, strsize = struct.unpack("<IIII", obj[pos + 8:pos + 24])
            strings = obj[stroff:stroff + strsize]
            for i in range(nsyms):
                strx, ntype, _sect, _desc, _value = struct.unpack("<IBBHQ", obj[symoff + i * 16:symoff + i * 16 + 16])
                if ntype & 0xE0:  # debugger (stab) entries
                    continue
                end = strings.find(b"\0", strx)
                name = strings[strx:end].decode(errors="replace")
                if ntype & 0x0E == 0:  # N_UNDF
                    undefined.add(name)
                elif ntype & 0x01:  # N_EXT
                    defined.add(name)
        pos += cmdsize
    return defined, undefined


def diff_object(ref, new):
    a = macho_parts(ref)
    b = macho_parts(new)
    rows = []
    for key in sorted(set(a) | set(b)):
        if key not in a:
            rows.append((key, "only in rebuilt", len(b[key])))
        elif key not in b:
            rows.append((key, "only in reference", len(a[key])))
        elif a[key] != b[key]:
            rows.append((key, "%d -> %d bytes" % (len(a[key]), len(b[key])), None))
    return rows


DWARF_LINES = 40  # diff lines per object in the report


def dwarf_dump(obj):
    """`dwarfdump --debug-info` of one object as lines, without the header naming the file; None - no dwarfdump."""
    tool = ["xcrun", "dwarfdump"] if shutil.which("xcrun") else (["dwarfdump"] if shutil.which("dwarfdump") else None)
    if tool is None:
        return None
    fd, path = tempfile.mkstemp(suffix=".o")
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(obj)
        r = subprocess.run(tool + ["--debug-info", path], capture_output=True, text=True)
    finally:
        os.unlink(path)
    return [line for line in r.stdout.splitlines() if path not in line]


def dwarf_diff(ref, new, context=6):
    """The changed DIEs of two objects with `context` lines around (DW_AT_name, DW_AT_decl_file nearby);
    [] - the dumps are the same, None - no dwarfdump here."""
    a, b = dwarf_dump(ref), dwarf_dump(new)
    if a is None or b is None:
        return None
    return list(difflib.unified_diff(a, b, "reference", "rebuilt", n=context, lineterm=""))


def compare(ref_path, new_path, title):
    ref = fat_slices(open(ref_path, "rb").read())
    new = fat_slices(open(new_path, "rb").read())
    lines = ["## " + title, "", "reference: `%s`, rebuilt: `%s`" % (ref_path, new_path), ""]
    ok = True
    if list(ref) != list(new):
        lines.append("- slice order differs: %s vs %s" % (list(ref), list(new)))
    for arch in ref:
        if arch not in new:
            lines.append("- %s: missing in rebuilt" % arch)
            ok = False
            continue
        rm = ar_members(ref[arch])
        nm = ar_members(new[arch])
        rmap = {m[0]: m for m in rm}
        nmap = {m[0]: m for m in nm}
        same = [n for n, _m, body in rm if n in nmap and nmap[n][2] == body]
        lines.append("### %s: %d of %d members identical" % (arch, len(same), len(rm)))
        if [m[0] for m in rm] != [m[0] for m in nm]:
            lines.append("- member order or set differs: %s" % [m[0] for m in nm])
        meta_diff = sorted({k for n, meta, _b in rm if n in nmap for k in meta if meta[k] != nmap[n][1][k]})
        if meta_diff:
            lines.append("- ar header fields that differ (expected between machines): %s" % ", ".join(meta_diff))
        for name, _meta, body in rm:
            if name not in nmap:
                lines.append("- `%s`: missing in rebuilt" % name)
                ok = False
                continue
            other = nmap[name][2]
            if other == body:
                continue
            ok = False
            lines.append("- `%s`: %d -> %d bytes" % (name, len(body), len(other)))
            if name == "__.SYMDEF" or name.startswith("__.SYMDEF"):
                continue
            rd, ru = symbol_names(body)
            nd, nu = symbol_names(other)
            if rd == nd and ru == nu:
                lines.append("  - symbol names (defined %d, undefined %d): identical" % (len(rd), len(ru)))
            else:
                for label, a, b in (("defined", rd, nd), ("undefined", ru, nu)):
                    if a - b:
                        lines.append("  - %s only in reference: %s" % (label, ", ".join(sorted(a - b)[:12])))
                    if b - a:
                        lines.append("  - %s only in rebuilt: %s" % (label, ", ".join(sorted(b - a)[:12])))
            parts = diff_object(body, other)
            if not SUMMARY:
                for key, what, _n in parts:
                    lines.append("  - %s: %s" % (key, what))
            else:
                lines.append("  - parts that differ: %s" % ", ".join(k for k, _w, _n in parts))
            if any(k == "__DWARF,__debug_info" for k, _w, _n in parts):
                d = dwarf_diff(body, other)
                if d is None:
                    lines.append("  - debug info DIEs: no dwarfdump here, not decoded")
                elif not d:
                    lines.append("  - debug info DIEs: dwarfdump output identical (the bytes are offsets or forms)")
                else:
                    lines.append("  - debug info DIEs that differ (dwarfdump --debug-info, %d diff lines%s):"
                                 % (len(d), ", the first %d" % DWARF_LINES if len(d) > DWARF_LINES else ""))
                    lines.append("")
                    lines.append("    ```diff")
                    lines.extend("    " + x for x in d[:DWARF_LINES])
                    lines.append("    ```")
                    lines.append("")
        for name in nmap:
            if name not in rmap:
                lines.append("- `%s`: only in rebuilt" % name)
                ok = False
        lines.append("")
    return ok, "\n".join(lines)


def main(argv):
    args = list(argv)
    global SUMMARY
    title = "libqios comparison"
    if "--summary" in args:
        SUMMARY = True
        args.remove("--summary")
    if "--title" in args:
        i = args.index("--title")
        title = args[i + 1]
        del args[i:i + 2]
    if len(args) != 2:
        print(__doc__)
        return 2
    ok, report = compare(args[0], args[1], title)
    print(report)
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
