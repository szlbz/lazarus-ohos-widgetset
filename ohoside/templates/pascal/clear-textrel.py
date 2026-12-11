#!/usr/bin/env python3
"""Remove DT_TEXTREL from an ELF shared object.

x86_64-ohos FPC emits VMT pointer tables with absolute relocations. We link
with -z notext so lld accepts them and places all relocation targets in a
writable PT_LOAD (verified separately). lld still stamps DT_TEXTREL into
.dynamic, which makes the OHOS module loader reject the .so with EACCES even
though no read-only relocation remains. Rewrite that dynamic entry to
DT_DEBUG (a harmless no-op tag for shared objects) and recompute DT_FLAGS.
"""
import struct
import sys

DT_NULL = 0
DT_FLAGS = 30
DT_DEBUG = 21
DT_TEXTREL = 22
DF_TEXTREL = 0x04

path = sys.argv[1]
with open(path, "r+b") as f:
    data = bytearray(f.read())

    is64 = data[4] == 2
    endian = "<" if data[5] == 1 else ">"
    if not is64:
        raise SystemExit("only ELF64 supported")

    e_shoff = struct.unpack_from(endian + "Q", data, 0x28)[0]
    e_shentsize = struct.unpack_from(endian + "H", data, 0x3A)[0]
    e_shnum = struct.unpack_from(endian + "H", data, 0x3C)[0]
    e_shstrndx = struct.unpack_from(endian + "H", data, 0x3E)[0]

    def shdr(i):
        off = e_shoff + i * e_shentsize
        name, typ = struct.unpack_from(endian + "II", data, off)
        addr, offset, size = struct.unpack_from(endian + "QQQ", data, off + 16)
        return name, typ, addr, offset, size

    _, _, _, str_off, str_size = shdr(e_shstrndx)
    strings = bytes(data[str_off:str_off + str_size])

    dyn_off = dyn_size = None
    for i in range(e_shnum):
        name, typ, addr, off, size = shdr(i)
        sname = strings[name:strings.find(b"\0", name)].decode("ascii", "replace")
        if sname == ".dynamic":
            dyn_off, dyn_size = off, size
            break
    if dyn_off is None:
        raise SystemExit(".dynamic not found")

    entry_size = 16
    changed_textrel = 0
    cleared_df = 0
    for pos in range(dyn_off, dyn_off + dyn_size, entry_size):
        tag, val = struct.unpack_from(endian + "QQ", data, pos)
        if tag == DT_TEXTREL:
            struct.pack_into(endian + "QQ", data, pos, DT_DEBUG, 0)
            changed_textrel += 1
        elif tag == DT_FLAGS and (val & DF_TEXTREL):
            struct.pack_into(endian + "QQ", data, pos, DT_FLAGS, val & ~DF_TEXTREL)
            cleared_df += 1

    f.seek(0)
    f.write(data)

print(f"patched {path}: DT_TEXTREL entries={changed_textrel}, DT_FLAGS cleared={cleared_df}")
