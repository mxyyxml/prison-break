"""Replace the Godot icon inside a Windows export template build with the game's icon.

Godot 4.3 normally does this with rcedit under Wine; this patches the PE resources directly so the
build pipeline works on machines without Wine. Each replacement image must fit in the existing slot.
Usage: python3 tools/build/patch_icon.py <game.exe> <icon.ico>
"""
import struct, sys
import pefile

exe, ico = sys.argv[1], sys.argv[2]
raw = open(ico, 'rb').read()
_, _, count = struct.unpack_from('<HHH', raw, 0)
images = {}
for i in range(count):
    w, h, _, _, _, _, size, off = struct.unpack_from('<BBBBHHII', raw, 6 + i * 16)
    images[w or 256] = raw[off:off + size]

pe = pefile.PE(exe)
data = bytearray(open(exe, 'rb').read())
rt = {e.id: e for e in pe.DIRECTORY_ENTRY_RESOURCE.entries}
group = rt[14].directory.entries[0].directory.entries[0].data.struct
gofs = pe.get_offset_from_rva(group.OffsetToData)
_, _, n = struct.unpack_from('<HHH', data, gofs)
slots = {}
for i in range(n):
    e = gofs + 6 + i * 14
    w, h, _, _, _, _, size, icon_id = struct.unpack_from('<BBBBHHIH', data, e)
    slots[icon_id] = (w or 256, e)
patched = 0
for d in rt[3].directory.entries:
    entry = d.directory.entries[0].data.struct
    w, gentry = slots[d.id]
    img = images.get(w)
    if img is None or len(img) > entry.Size:
        print(f'skip {w}px (no image or too large: {len(img) if img else 0} > {entry.Size})'); continue
    off = pe.get_offset_from_rva(entry.OffsetToData)
    data[off:off + entry.Size] = img + b'\0' * (entry.Size - len(img))
    struct.pack_into('<I', data, entry.get_file_offset() + 4, len(img))   # IMAGE_RESOURCE_DATA_ENTRY.Size
    struct.pack_into('<I', data, gentry + 8, len(img))                    # GRPICONDIRENTRY.dwBytesInRes
    patched += 1
open(exe, 'wb').write(data)
pe2 = pefile.PE(exe); pe2.close()   # sanity: still parses
print(f'patched {patched}/{n} icon images')
assert patched == n, 'not every icon size was replaced'
