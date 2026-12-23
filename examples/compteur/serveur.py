"""Compte les visites. Le total est gardé dans DATA_DIR et survit aux republications."""
import os
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

FICHIER = Path(os.environ.get("DATA_DIR", "/app/data")) / "visites.txt"


class Compteur(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/":
            self.send_error(404)
            return
        total = int(FICHIER.read_text()) + 1 if FICHIER.exists() else 1
        FICHIER.write_text(str(total))
        page = f"<!DOCTYPE html><meta charset=utf-8><title>Compteur</title><h1>Visites : {total}</h1>"
        corps = page.encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(corps)))
        self.end_headers()
        self.wfile.write(corps)


if __name__ == "__main__":
    FICHIER.parent.mkdir(parents=True, exist_ok=True)
    HTTPServer(("0.0.0.0", int(os.environ.get("PORT", "8080"))), Compteur).serve_forever()
