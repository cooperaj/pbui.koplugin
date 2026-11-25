#!/usr/bin/env python3
"""Extract the Qt resources (QML, JS, images) compiled into a binary, by path.

Finds each rcc bundle's three tables (names, data, tree) by their shapes, then walks the
tree. Used on the firmware's reader for reference only: its files are PocketBook's own,
so they go under reference/, which git ignores.

    scripts/extract-qrc.py <binary> <output-dir>
"""
import os
import struct
import sys
import zlib


def name_entry(data, i):
    """A names-table entry at i: (name, next offset), or None."""
    if i + 6 > len(data):
        return None
    n = struct.unpack_from(">H", data, i)[0]
    if not 1 <= n <= 200 or i + 6 + 2 * n > len(data):
        return None
    raw = data[i + 6:i + 6 + 2 * n]
    if any(raw[k] != 0 or not 32 <= raw[k + 1] < 127 for k in range(0, len(raw), 2)):
        return None
    return raw.decode("utf-16-be"), i + 6 + 2 * n


def name_tables(data):
    """Start offsets of runs of at least three consecutive name entries."""
    starts, seen = [], set()
    for i in range(len(data) - 8):
        if i in seen or not name_entry(data, i):
            continue
        run, j = [], i
        while (e := name_entry(data, j)):
            run.append(j)
            j = e[1]
        if len(run) >= 3:
            starts.append(i)
            seen.update(run)
    return starts


def trees(data):
    """Candidate tree tables: a root directory record (name 0, flags 2, first child 1)."""
    out = []
    for i in range(0, len(data) - 22, 2):
        name, flags, count, first = struct.unpack_from(">IHII", data, i)
        if name == 0 and flags == 2 and first == 1 and 0 < count < 500:
            out.append(i)
    return out


def walk(data, tree, names, rec_size, index=0, path=""):
    name_off, flags = struct.unpack_from(">IH", data, tree + index * rec_size)
    e = name_entry(data, names + name_off) if index else ("", 0)
    if not e:
        raise ValueError
    here = path + "/" + e[0] if index else ""
    if flags & 2:
        count, first = struct.unpack_from(">II", data, tree + index * rec_size + 6)
        if count > 2000:
            raise ValueError
        for k in range(count):
            yield from walk(data, tree, names, rec_size, first + k, here)
    else:
        offset = struct.unpack_from(">I", data, tree + index * rec_size + 10)[0]
        yield here, flags, offset


def payload(data, start, offset, flags):
    size = struct.unpack_from(">I", data, start + offset)[0]
    body = data[start + offset + 4:start + offset + 4 + size]
    if flags & 1:  # zlib, prefixed with the uncompressed size
        return zlib.decompress(body[4:])
    if flags & 4:
        raise ValueError("zstd-compressed resource")
    return body


def data_starts(data, files, flags_of):
    """Data-table starts that make every file's payload decode."""
    first_zlib = next((p for p, f, o in files if f & 1), None)
    probes = range(len(data)) if first_zlib is None else None
    if first_zlib is not None:
        off = files[[p for p, _, _ in files].index(first_zlib)][2]
        # a zlib payload is [size][uncompressed size][0x78 ...]
        probes = [i - 8 - off for i in range(len(data) - 1)
                  if data[i] == 0x78 and data[i + 1] in (0x01, 0x5E, 0x9C, 0xDA) and i - 8 - off >= 0]
    for s in probes:
        try:
            for p, f, o in files:
                payload(data, s, o, f)
            return s
        except Exception:
            continue
    return None


def main():
    binary, out = sys.argv[1], sys.argv[2]
    data = open(binary, "rb").read()
    names_list, total = name_tables(data), 0
    for tree in trees(data):
        for names in names_list:
            for rec_size in (22, 14):
                try:
                    files = list(walk(data, tree, names, rec_size))
                except (ValueError, struct.error):
                    continue
                # a false match yields names like "tts"; real resources have extensions
                if not files or not all("." in path.rsplit("/", 1)[-1] for path, _, _ in files):
                    continue
                start = data_starts(data, files, None)
                if start is None:
                    continue
                for path, flags, offset in files:
                    dest = os.path.join(out, path.lstrip("/"))
                    os.makedirs(os.path.dirname(dest), exist_ok=True)
                    with open(dest, "wb") as f:
                        f.write(payload(data, start, offset, flags))
                total += len(files)
                print(f"bundle at {tree:#x}: {len(files)} files", file=sys.stderr)
                break
            else:
                continue
            break
    print(f"{total} files extracted to {out}", file=sys.stderr)


if __name__ == "__main__":
    main()
