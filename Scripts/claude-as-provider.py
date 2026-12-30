"""An OpenAI-compatible server on 127.0.0.1 that answers with this computer's own Claude Code, for trying an AI feature
of the app where no provider is set up: claude-as-provider.py [port] [model]"""
import json
import subprocess
import sys
import tempfile
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8791
MODEL = sys.argv[2] if len(sys.argv) > 2 else "haiku"


def text(content):
    return content if isinstance(content, str) else "\n".join(part.get("text", "") for part in content)


def prompt(messages):
    if len(messages) == 1:
        return text(messages[0]["content"])
    turns = "\n\n".join("<%s>\n%s\n</%s>" % (m["role"], text(m["content"]), m["role"]) for m in messages)
    return "The conversation so far. Write only the assistant's next turn.\n\n" + turns


def answer(body):
    system = "\n\n".join(text(m["content"]) for m in body["messages"] if m["role"] == "system")
    messages = [m for m in body["messages"] if m["role"] != "system"]
    started = time.time()
    with tempfile.TemporaryDirectory() as empty:
        done = subprocess.run(
            ["claude", "-p", "--model", MODEL, "--tools", "", "--setting-sources", "", "--strict-mcp-config",
             "--no-session-persistence", "--system-prompt", system],
            input=prompt(messages), capture_output=True, text=True, timeout=110, cwd=empty)
    if done.returncode != 0:
        raise RuntimeError((done.stderr or done.stdout).strip()[:300])
    print("answered in %.1f s, %d turns in, %d characters out" % (time.time() - started, len(messages), len(done.stdout)), flush=True)
    return done.stdout.strip()


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        try:
            events = [{"choices": [{"delta": {"content": answer(body)}}]}, {"choices": [{"delta": {}, "finish_reason": "stop"}]}]
        except (RuntimeError, OSError, subprocess.TimeoutExpired) as error:
            self.reply(500, "application/json", json.dumps({"error": {"message": str(error)[:300]}}))
            return
        self.reply(200, "text/event-stream", "".join("data: %s\n\n" % json.dumps(e) for e in events) + "data: [DONE]\n\n")

    def reply(self, status, kind, payload):
        data = payload.encode()
        self.send_response(status)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
