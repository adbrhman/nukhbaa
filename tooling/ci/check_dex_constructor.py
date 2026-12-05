#!/usr/bin/env python3
"""Fail when a class survives in the dex files of an APK or AAB without a constructor.

Usage: check_dex_constructor.py 'Landroidx/work/impl/WorkDatabase_Impl;' FILE...

Why: WorkManager 2.7.0 bundles Room 2.2.5, which creates its database with
Class.newInstance(). R8 full mode keeps the class but drops its implicit
constructor, so the app dies at start-up with "Failed to create an instance
of androidx.work.impl.WorkDatabase" (Play build 919, 2026-12-05).

Each FILE is a zip (an APK or an AAB). Every entry that is a classes*.dex file
is read: classes.dex, classes2.dex in an APK, base/dex/classes.dex in an AAB.
Exit 0: the class is absent, or every copy of it has a <init> direct method.
Exit 1: some copy has none, or a FILE has no dex at all.
"""
import struct
import sys
import zipfile


def uleb(b, o):
    r = 0
    s = 0
    while True:
        x = b[o]
        o += 1
        r |= (x & 0x7F) << s
        s += 7
        if not x & 0x80:
            return r, o


def mutf8(b, o):
    _, o = uleb(b, o)
    e = b.index(0, o)
    return b[o:e].decode("utf-8", "replace")


def direct_methods(b, want):
    """Return {descriptor: [direct method names]} for the wanted class."""
    (_ssz, soff, _tsz, toff, _psz, _poff, _fsz, _foff, _msz, moff, csz, coff) = struct.unpack_from("<IIIIIIIIIIII", b, 0x38)

    def string(i):
        return mutf8(b, struct.unpack_from("<I", b, soff + 4 * i)[0])

    def type_name(i):
        return string(struct.unpack_from("<I", b, toff + 4 * i)[0])

    found = {}
    for ci in range(csz):
        cidx, _acc, _sup, _ifc, _src, _ann, cdata, _sval = struct.unpack_from("<IIIIIIII", b, coff + 32 * ci)
        if type_name(cidx) != want:
            continue
        names = []
        if cdata:
            p = cdata
            sf, p = uleb(b, p)
            inf, p = uleb(b, p)
            dm, p = uleb(b, p)
            _vm, p = uleb(b, p)
            for _ in range(sf + inf):
                _, p = uleb(b, p)
                _, p = uleb(b, p)
            idx = 0
            for _ in range(dm):
                d, p = uleb(b, p)
                idx += d
                _, p = uleb(b, p)
                _, p = uleb(b, p)
                _cl, _pr, ni = struct.unpack_from("<HHI", b, moff + 8 * idx)
                names.append(string(ni))
        found[want] = names
    return found


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 2
    want = argv[1]
    bad = []
    for path in argv[2:]:
        z = zipfile.ZipFile(path)
        dex = [n for n in z.namelist() if n.endswith(".dex") and n.rsplit("/", 1)[-1].startswith("classes")]
        if not dex:
            bad.append("%s: no classes*.dex inside" % path)
            continue
        seen = 0
        for n in sorted(dex):
            res = direct_methods(z.read(n), want)
            if want not in res:
                continue
            seen += 1
            if "<init>" not in res[want]:
                bad.append("%s!%s: %s has no <init> (R8 dropped it)" % (path, n, want))
        print("%s: %d dex files, %s %s" % (path, len(dex), want, "present with <init>" if seen and not any(path in x for x in bad) else ("absent" if not seen else "BROKEN")))
    if bad:
        print("ERROR: " + "; ".join(bad))
        print("Fix: keep the constructor in android/app/proguard-rules.pro and hook the file to the release build type.")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
