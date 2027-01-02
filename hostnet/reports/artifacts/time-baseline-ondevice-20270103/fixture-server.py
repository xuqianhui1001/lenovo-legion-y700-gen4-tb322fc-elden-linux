#!/usr/bin/env python3
# Temporary captive portal: 302 redirect for HTTP requests (netns: device loopback).
from http.server import BaseHTTPRequestHandler, HTTPServer

class Handler(BaseHTTPRequestHandler):
    def _302(self):
        self.send_response(302)
        self.send_header('Location', 'http://captive.example/login')
        self.send_header('Content-Length', '0')
        self.end_headers()

    do_GET = _302
    do_HEAD = _302

    def log_message(self, *args):
        pass

HTTPServer(('127.0.0.1', 80), Handler).serve_forever()
