from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from functools import partial
import threading, webbrowser
root=Path(__file__).resolve().parent
handler=partial(SimpleHTTPRequestHandler,directory=str(root))
for port in range(8765,8790):
    try:
        server=ThreadingHTTPServer(('127.0.0.1',port),handler)
        break
    except OSError:
        continue
else:
    raise RuntimeError('No local port available')
url=f'http://127.0.0.1:{port}/'
print('ShellStorm2 Design Hub: '+url,flush=True)
threading.Timer(0.5,lambda:webbrowser.open(url)).start()
try:
    server.serve_forever()
except KeyboardInterrupt:
    server.server_close()
