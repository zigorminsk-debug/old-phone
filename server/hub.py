#!/usr/bin/env python3
"""
old-phone-hub — лёгкий локальный сервер для старого Android-телефона под Termux.

Возможности (только стандартная библиотека Python, без pip-зависимостей):
  * GET  /                 — веб-дашборд (живые показатели)
  * GET  /api/status       — JSON с телеметрией телефона
  * GET  /api/events       — SSE-поток телеметрии в реальном времени
  * POST /api/action       — выполнить действие (фонарь, уведомление, TTS, вибрация)

Телеметрия берётся из `termux-battery-status` и /proc. Если termux-*
утилит нет, соответствующие поля просто отсутствуют.
"""

import json
import os
import queue
import subprocess
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse, parse_qs

ROOT = Path(__file__).resolve().parent.parent
WEB_DIR = ROOT / "web"
CONFIG_PATH = ROOT / "config" / "hub.json"

DEFAULT_CONFIG = {
    "host": "0.0.0.0",
    "port": 8080,
    "auth_token": "",          # если задать — требуется ?token=... или заголовок X-Token
    "poll_interval": 3,        # секунд между рассылками SSE
    "allowed_actions": ["torch", "notify", "tts", "vibrate"],
}

MIME = {
    ".html": "text/html; charset=utf-8",
    ".js": "application/javascript; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".json": "application/json; charset=utf-8",
    ".svg": "image/svg+xml",
    ".ico": "image/x-icon",
}


# --------------------------------------------------------------------------- #
# Конфигурация
# --------------------------------------------------------------------------- #
def load_config():
    cfg = dict(DEFAULT_CONFIG)
    if CONFIG_PATH.exists():
        try:
            cfg.update(json.loads(CONFIG_PATH.read_text()))
        except Exception as exc:  # никогда не падаем из-за конфига
            print(f"[warn] не удалось прочитать {CONFIG_PATH}: {exc}")
    return cfg


CONFIG = load_config()


# --------------------------------------------------------------------------- #
# Утилиты вызова внешних команд
# --------------------------------------------------------------------------- #
def run(cmd):
    """Запустить команду и вернуть (stdout, returncode) или (None, -1)."""
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=5)
        return r.stdout, r.returncode
    except Exception:
        return None, -1


# --------------------------------------------------------------------------- #
# Телеметрия телефона
# --------------------------------------------------------------------------- #
def get_battery():
    out, code = run(["termux-battery-status"])
    if code == 0 and out:
        try:
            return json.loads(out)
        except Exception:
            return None
    return None


def get_load():
    try:
        with open("/proc/loadavg") as f:
            parts = f.read().split()
        return {
            "load1": float(parts[0]),
            "load5": float(parts[1]),
            "load15": float(parts[2]),
        }
    except Exception:
        return {}


def get_memory():
    try:
        info = {}
        with open("/proc/meminfo") as f:
            for line in f:
                key, _, val = line.partition(":")
                val = val.strip().split()
                if len(val) == 2 and val[1] == "kB":
                    info[key.strip()] = int(val[0]) * 1024
        total = info.get("MemTotal")
        available = info.get("MemAvailable") or (
            info.get("MemFree", 0) + info.get("Buffers", 0) + info.get("Cached", 0)
        )
        if total:
            return {
                "mem_total": total,
                "mem_available": available,
                "mem_used": total - available,
                "mem_percent": round((total - available) / total * 100, 1),
            }
    except Exception:
        return {}
    return {}


def get_storage():
    out, code = run(["df", "-P", "/data"])
    if code == 0 and out:
        lines = out.strip().splitlines()
        if len(lines) >= 2:
            cols = lines[1].split()
            if len(cols) >= 5:
                total = int(cols[1]) * 1024
                used = int(cols[2]) * 1024
                avail = int(cols[3]) * 1024
                return {
                    "storage_total": total,
                    "storage_used": used,
                    "storage_available": avail,
                    "storage_percent": round(used / total * 100, 1),
                    "storage_mount": cols[5] if len(cols) > 5 else "/data",
                }
    return {}


def get_uptime():
    try:
        with open("/proc/uptime") as f:
            secs = float(f.read().split()[0])
        return {"uptime_seconds": int(secs)}
    except Exception:
        return {}


def get_telemetry():
    data = {
        "ts": int(time.time()),
        "hostname": os.uname().nodename if hasattr(os, "uname") else "old-phone",
    }
    batt = get_battery()
    if batt:
        data["battery"] = {
            "percentage": batt.get("percentage"),
            "status": batt.get("status"),
            "plugged": batt.get("plugged"),
            "temperature_c": round((batt.get("temperature") or 0) / 10, 1),
            "health": batt.get("health"),
        }
    data.update(get_load())
    data.update(get_memory())
    data.update(get_storage())
    data.update(get_uptime())
    return data


def human_bytes(n):
    if not n:
        return "—"
    units = ["B", "KB", "MB", "GB", "TB"]
    i = 0
    while n >= 1024 and i < len(units) - 1:
        n /= 1024
        i += 1
    return f"{n:.1f} {units[i]}"


# --------------------------------------------------------------------------- #
# Действия (управление телефоном как узлом умного дома)
# --------------------------------------------------------------------------- #
def do_action(name, args):
    if name not in CONFIG.get("allowed_actions", []):
        return {"ok": False, "error": f"action '{name}' not allowed"}

    args = args or {}
    if name == "torch":
        state = args.get("state", "on")
        run(["termux-torch", state])
        return {"ok": True, "action": "torch", "state": state}

    if name == "notify":
        title = args.get("title", "old-phone-hub")
        content = args.get("content", "Уведомление с хаба")
        run(["termux-notification", "--title", title, "--content", content])
        return {"ok": True, "action": "notify"}

    if name == "tts":
        text = args.get("text", "")
        run(["termux-tts-speak", text])
        return {"ok": True, "action": "tts", "text": text}

    if name == "vibrate":
        ms = int(args.get("ms", 500))
        run(["termux-vibrate", "-d", str(ms)])
        return {"ok": True, "action": "vibrate", "ms": ms}

    return {"ok": False, "error": "unknown action"}


# --------------------------------------------------------------------------- #
# SSE-вещание телеметрии
# --------------------------------------------------------------------------- #
class Broadcaster:
    def __init__(self):
        self._subscribers = set()
        self._lock = threading.Lock()
        self._thread = threading.Thread(target=self._loop, daemon=True)

    def start(self):
        self._thread.start()

    def subscribe(self):
        q = queue.Queue(maxsize=64)
        with self._lock:
            self._subscribers.add(q)
        return q

    def unsubscribe(self, q):
        with self._lock:
            self._subscribers.discard(q)

    def _loop(self):
        while True:
            payload = f"data: {json.dumps(get_telemetry())}\n\n"
            with self._lock:
                dead = []
                for q in self._subscribers:
                    try:
                        q.put_nowait(payload)
                    except Exception:
                        dead.append(q)
                for q in dead:
                    self._subscribers.discard(q)
            time.sleep(CONFIG.get("poll_interval", 3))


BROADCASTER = Broadcaster()


# --------------------------------------------------------------------------- #
# HTTP-обработчик
# --------------------------------------------------------------------------- #
def check_auth(handler):
    token = CONFIG.get("auth_token", "")
    if not token:
        return True
    qs = parse_qs(urlparse(handler.path).query)
    if qs.get("token", [""])[0] == token:
        return True
    return handler.headers.get("X-Token") == token


class Handler(BaseHTTPRequestHandler):
    # Тихие логи
    def log_message(self, *args):
        pass

    def _send(self, code, body, ctype="application/json; charset=utf-8"):
        if isinstance(body, (dict, list)):
            body = json.dumps(body, ensure_ascii=False)
        if isinstance(body, str):
            body = body.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(body)

    def _auth_fail(self):
        self._send(401, {"error": "unauthorized"}, ctype="application/json")
        return True
    def do_GET(self):
        if not check_auth(self):
            return self._auth_fail()

        parsed = urlparse(self.path)
        path = parsed.path

        if path == "/" or path == "/index.html":
            return self._serve_static("index.html")

        if path == "/api/status":
            return self._send(200, get_telemetry())

        if path == "/api/events":
            return self._serve_sse()

        if path.startswith("/static/") or path in ("/app.js", "/style.css"):
            fname = path.lstrip("/")
            return self._serve_static(fname)

        self._send(404, {"error": "not found"})

    def _serve_static(self, fname):
        fpath = (WEB_DIR / fname).resolve()
        if not str(fpath).startswith(str(WEB_DIR.resolve())) or not fpath.exists():
            self._send(404, {"error": "not found"})
            return
        ctype = MIME.get(fpath.suffix, "application/octet-stream")
        try:
            body = fpath.read_bytes()
        except Exception:
            self._send(500, {"error": "read error"})
            return
        self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _serve_sse(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream; charset=utf-8")
        self.send_header("Cache-Control", "no-cache")
        self.send_header("X-Accel-Buffering", "no")
        self.end_headers()
        q = BROADCASTER.subscribe()
        try:
            self.wfile.write(b": connected\n\n")
            self.wfile.flush()
            while True:
                try:
                    chunk = q.get(timeout=30)
                except queue.Empty:
                    self.wfile.write(b": ping\n\n")
                    self.wfile.flush()
                    continue
                self.wfile.write(chunk.encode("utf-8"))
                self.wfile.flush()
        except Exception:
            pass
        finally:
            BROADCASTER.unsubscribe(q)

    def do_POST(self):
        if not check_auth(self):
            return self._auth_fail()

        parsed = urlparse(self.path)
        if parsed.path != "/api/action":
            self._send(404, {"error": "not found"})
            return

        length = int(self.headers.get("Content-Length", 0) or 0)
        raw = self.rfile.read(length) if length else b"{}"
        try:
            payload = json.loads(raw or b"{}")
        except Exception:
            self._send(400, {"error": "invalid JSON"})
            return

        name = payload.get("action")
        args = payload.get("args", {})
        self._send(200, do_action(name, args))


def main():
    host = CONFIG.get("host", "0.0.0.0")
    port = int(CONFIG.get("port", 8080))
    BROADCASTER.start()
    httpd = ThreadingHTTPServer((host, port), Handler)
    print(f"old-phone-hub запущен на http://{host}:{port}")
    print("Откройте в браузере: http://<IP-телефона>:" + str(port))
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print("\nОстановка.")
        httpd.shutdown()


if __name__ == "__main__":
    main()
