"""Tiny demo receiver: POST /sync upserts days + workouts into SQLite; GET /days lists them.
Standard library only. Run: python3 Server/receiver.py [port]"""
import json, sqlite3, sys
from http.server import BaseHTTPRequestHandler, HTTPServer

db = sqlite3.connect("healthbridge.db", check_same_thread=False)
db.execute("CREATE TABLE IF NOT EXISTS days (device TEXT, day TEXT, steps INT, hr REAL, sleep REAL, PRIMARY KEY (device, day))")
db.execute("CREATE TABLE IF NOT EXISTS workouts (id TEXT PRIMARY KEY, device TEXT, kind TEXT, start TEXT, minutes REAL, kcal REAL)")

class Handler(BaseHTTPRequestHandler):
    def _reply(self, code, body):
        data = json.dumps(body).encode()
        self.send_response(code); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data))); self.end_headers(); self.wfile.write(data)

    def do_POST(self):
        if self.path != "/sync": return self._reply(404, {"error": "not found"})
        try:
            p = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))))
            for d in p["days"]:
                db.execute("INSERT OR REPLACE INTO days VALUES (?,?,?,?,?)",
                           (p["deviceId"], d["day"], d["steps"], d.get("restingHeartRate"), d["sleepHours"]))
            for w in p["workouts"]:
                db.execute("INSERT OR REPLACE INTO workouts VALUES (?,?,?,?,?,?)",
                           (w["id"], p["deviceId"], w["kind"], w["start"], w["durationMinutes"], w.get("energyKcal")))
            db.commit()
        except (KeyError, ValueError, TypeError):
            return self._reply(400, {"error": "bad payload"})
        self._reply(200, {"days": len(p["days"]), "workouts": len(p["workouts"])})

    def do_GET(self):
        if self.path != "/days": return self._reply(404, {"error": "not found"})
        rows = db.execute("SELECT device, day, steps, hr, sleep FROM days ORDER BY day").fetchall()
        self._reply(200, [dict(zip(("device", "day", "steps", "restingHeartRate", "sleepHours"), r)) for r in rows])

if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8787
    print(f"listening on 127.0.0.1:{port}")
    HTTPServer(("127.0.0.1", port), Handler).serve_forever()
