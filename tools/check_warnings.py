"""Lista las advertencias de GDScript de todo el proyecto (las mismas que
muestra el editor), usando el servidor de lenguaje de Godot.

Uso: GODOT=/ruta/a/godot python3 tools/check_warnings.py [carpeta del proyecto]
Sale con codigo 1 si hay alguna advertencia.
"""
import json, socket, subprocess, time, os, sys, glob
root = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else ".")
proc = subprocess.Popen([os.environ.get("GODOT", "godot"),"--headless","--editor","--lsp-port","6008","--path",root], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
time.sleep(25)
s = socket.create_connection(("127.0.0.1", 6008))
s.settimeout(1.0)
buf = b""
def send(obj):
    data = json.dumps(obj).encode()
    s.sendall(b"Content-Length: %d\r\n\r\n" % len(data) + data)
def read_all(wait):
    global buf
    msgs = []
    end = time.time() + wait
    while time.time() < end:
        try:
            chunk = s.recv(65536)
            if not chunk: break
            buf += chunk
        except socket.timeout:
            pass
        while True:
            i = buf.find(b"\r\n\r\n")
            if i < 0: break
            header = buf[:i].decode()
            n = int([l for l in header.split("\r\n") if l.lower().startswith("content-length")][0].split(":")[1])
            if len(buf) < i + 4 + n: break
            msgs.append(json.loads(buf[i+4:i+4+n])); buf = buf[i+4+n:]
    return msgs
send({"jsonrpc":"2.0","id":1,"method":"initialize","params":{"processId":None,"rootUri":"file://"+root,"capabilities":{}}})
read_all(3)
send({"jsonrpc":"2.0","method":"initialized","params":{}})
files = [f for f in glob.glob(root+"/**/*.gd", recursive=True) if "/.godot/" not in f and "/addons/" not in f]
diags = {}
for f in files:
    send({"jsonrpc":"2.0","method":"textDocument/didOpen","params":{"textDocument":{"uri":"file://"+f,"languageId":"gdscript","version":1,"text":open(f).read()}}})
    for m in read_all(0.6):
        if m.get("method") == "textDocument/publishDiagnostics":
            d = m["params"]["diagnostics"]
            if d: diags[m["params"]["uri"]] = d
for m in read_all(3):
    if m.get("method") == "textDocument/publishDiagnostics":
        d = m["params"]["diagnostics"]
        if d: diags[m["params"]["uri"]] = d
for uri, d in diags.items():
    for x in d:
        print(uri.replace("file://"+root+"/",""), x["range"]["start"]["line"]+1, x.get("severity"), x["message"][:140])
print(f"{len(files)} scripts, {len(diags)} con advertencias")
proc.terminate()
sys.exit(1 if diags else 0)
