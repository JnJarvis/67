from __future__ import annotations

import json
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parent
CREDENTIALS_PATH = ROOT / "credentials.json"
STATE_PATH = ROOT / "state.json"
DEFAULT_STATE = {
    "householdEnabled": True,
    "tripAlertsEnabled": True,
    "batterySaverEnabled": True,
    "precisionModeEnabled": True,
    "motionAwarenessEnabled": True,
    "wifiOnlyUploads": False,
    "autoCheckInEnabled": True,
    "geofenceRadiusMiles": 1.0,
    "refreshIntervalMinutes": 5,
    "members": [],
}


def load_json(path: Path, default: dict) -> dict:
    if not path.exists():
        return default.copy()

    try:
        with path.open("r", encoding="utf-8") as handle:
            payload = json.load(handle)
    except (OSError, json.JSONDecodeError):
        return default.copy()

    if isinstance(payload, dict):
        return payload

    return default.copy()


def save_json(path: Path, payload: dict) -> None:
    with path.open("w", encoding="utf-8") as handle:
        json.dump(payload, handle, indent=2)
        handle.write("\n")


credentials = load_json(CREDENTIALS_PATH, {
    "relay_token": "demo-token",
    "pairing_code": "two-person-demo",
    "port": 8080,
    "household_name": "Two Person Circle",
})
state = load_json(STATE_PATH, DEFAULT_STATE)


class RelayHandler(BaseHTTPRequestHandler):
    server_version = "Life360CloneRelay/1.0"

    def _send_json(self, status: int, payload: dict) -> None:
        data = json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def _authorized(self) -> bool:
        relay_token = credentials.get("relay_token", "")
        pairing_code = credentials.get("pairing_code", "")
        token_header = self.headers.get("X-Relay-Token", "")
        pairing_header = self.headers.get("X-Pairing-Code", "")
        return (not relay_token or token_header == relay_token) and (not pairing_code or pairing_header == pairing_code)

    def do_GET(self) -> None:
        if self.path == "/health":
            self._send_json(200, {
                "status": "ok",
                "household": credentials.get("household_name", "Two Person Circle"),
                "timestamp": datetime.now(timezone.utc).isoformat(),
            })
            return

        if self.path == "/state":
            if not self._authorized():
                self._send_json(401, {"error": "unauthorized"})
                return

            self._send_json(200, state)
            return

        self._send_json(404, {"error": "not_found"})

    def do_POST(self) -> None:
        if self.path != "/state":
            self._send_json(404, {"error": "not_found"})
            return

        if not self._authorized():
            self._send_json(401, {"error": "unauthorized"})
            return

        try:
            length = int(self.headers.get("Content-Length", "0"))
            payload = json.loads(self.rfile.read(length) or b"{}")
        except (ValueError, json.JSONDecodeError):
            self._send_json(400, {"error": "invalid_json"})
            return

        if isinstance(payload, dict):
            payload["updatedAt"] = datetime.now(timezone.utc).isoformat()
            state.clear()
            state.update(payload)
            save_json(STATE_PATH, state)
            self._send_json(200, state)
            return

        self._send_json(400, {"error": "invalid_payload"})

    def log_message(self, format: str, *args) -> None:
        return


def main() -> None:
    port = int(credentials.get("port", 8080))
    server = ThreadingHTTPServer(("0.0.0.0", port), RelayHandler)
    print(f"Relay listening on http://0.0.0.0:{port}")
    print("Expose this port with ngrok if the app needs a public URL.")
    server.serve_forever()


if __name__ == "__main__":
    main()
