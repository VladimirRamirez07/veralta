"""Descarga solo las plantillas de exportacion que hacen falta (por ejemplo Windows).

Las plantillas oficiales de Godot vienen en un .tpz (zip) de 1.3 GB. Este
script lee el indice del zip remoto y pide solo los bytes de los archivos
pedidos, asi se bajan unos 110 MB en lugar de 1.3 GB.

Uso:
    python tools/fetch_templates.py <carpeta destino> version.txt web_nothreads_release.zip ...
Requiere requests.
"""
import struct, sys, zlib, requests
URL = "https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz"
def get(start, end):
    r = requests.get(URL, headers={"Range": f"bytes={start}-{end}"}, timeout=600)
    r.raise_for_status()
    return r.content
size = int(requests.head(URL, allow_redirects=True, timeout=60).headers["Content-Length"])
tail = get(size - 65536, size - 1)
i = tail.rfind(b"PK\x05\x06")
_, _, _, _, count, cd_size, cd_off, _ = struct.unpack("<IHHHHIIH", tail[i:i + 22])
if cd_off == 0xFFFFFFFF or count == 0xFFFF:  # zip64
    j = tail.rfind(b"PK\x06\x07")
    z64_off = struct.unpack("<Q", tail[j + 8:j + 16])[0]
    z64 = get(z64_off, z64_off + 55)
    count, cd_size, cd_off = struct.unpack("<QQQ", z64[32:56])
cd = get(cd_off, cd_off + cd_size - 1)
entries = {}
p = 0
while p < len(cd):
    (sig, _, _, _, method, _, _, _, csize, usize, nlen, xlen, clen, _, _, _, loff) = struct.unpack("<IHHHHHHIIIHHHHHII", cd[p:p + 46])
    name = cd[p + 46:p + 46 + nlen].decode()
    extra = cd[p + 46 + nlen:p + 46 + nlen + xlen]
    if 0xFFFFFFFF in (csize, usize, loff):
        q = 0
        while q < len(extra):
            hid, hl = struct.unpack("<HH", extra[q:q + 4])
            if hid == 1:
                vals = list(struct.unpack("<" + "Q" * (hl // 8), extra[q + 4:q + 4 + hl]))
                if usize == 0xFFFFFFFF: usize = vals.pop(0)
                if csize == 0xFFFFFFFF: csize = vals.pop(0)
                if loff == 0xFFFFFFFF: loff = vals.pop(0)
            q += 4 + hl
    entries[name] = (method, csize, usize, loff)
    p += 46 + nlen + xlen + clen
for want in sys.argv[2:]:
    name = next(n for n in entries if n.endswith(want))
    method, csize, usize, loff = entries[name]
    head = get(loff, loff + 29)
    nlen, xlen = struct.unpack("<HH", head[26:30])
    start = loff + 30 + nlen + xlen
    data = get(start, start + csize - 1)
    out = data if method == 0 else zlib.decompress(data, -15)
    open(sys.argv[1] + "/" + want, "wb").write(out)
    print(want, len(out))
