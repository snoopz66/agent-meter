#!/usr/bin/python3 -I
"""Capture one sanitised usage answer per provider, for test fixtures.

  python3 -I scripts/capture.py claude|codex|agy|copilot|cursor

Writes captures/<provider>.json (git-ignored) and prints it. Tokens are sent
only to their own provider. Review the output before you copy it to
Tests/AgentMeterCoreTests/Fixtures/.
"""

import argparse
import json
import os
import queue
import re
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import threading
import urllib.error
import urllib.request

EMAIL = re.compile(r"[^@\s\"']+@[^@\s\"']+\.[a-z]{2,}", re.I)
SECRET_KEY = re.compile(
  r"token|secret|email|login|uuid|account|organi[sz]ation|org_?id|user_?id|avatar|tracking|"
  r"full_?name|project|sub$|jwt",
  re.I,
)


def sanitise(value, key=""):
  if isinstance(value, dict):
    return {k: sanitise(v, k) for k, v in value.items()}
  if isinstance(value, list):
    return [sanitise(v, key) for v in value]
  if isinstance(value, str):
    if SECRET_KEY.search(key):
      return "redacted"
    return EMAIL.sub("user@example.com", value)
  if isinstance(value, int) and not isinstance(value, bool) and re.search(r"(^|_)id$", key, re.I):
    return 0
  return value


def http_json(url, headers, body=None):
  data = None if body is None else json.dumps(body).encode()
  request = urllib.request.Request(url, data=data, headers=headers, method="POST" if data else "GET")
  try:
    with urllib.request.urlopen(request, timeout=20) as response:
      return {"_status": response.status, "body": json.load(response)}
  except urllib.error.HTTPError as error:
    text = error.read().decode(errors="replace")
    try:
      parsed = json.loads(text)
    except ValueError:
      parsed = text[:2000]
    return {"_status": error.code, "body": parsed}


def tool(name):
  path = shutil.which(name)
  if not path:
    sys.exit(f"{name} is not installed")
  return path


def claude():
  raw = subprocess.run(
    ["/usr/bin/security", "find-generic-password", "-s", "Claude Code-credentials", "-w"],
    capture_output=True, text=True, check=True,
  ).stdout
  token = json.loads(raw)["claudeAiOauth"]["accessToken"]
  return http_json("https://api.anthropic.com/api/oauth/usage", {
    "Authorization": "Bearer " + token,
    "anthropic-beta": "oauth-2025-04-20",
    "Accept": "application/json",
  })


def copilot():
  token = subprocess.run([tool("gh"), "auth", "token"], capture_output=True, text=True, check=True).stdout.strip()
  return http_json("https://api.github.com/copilot_internal/user", {
    "Authorization": "Bearer " + token,
    "Accept": "application/json",
    "User-Agent": "agent-meter",
  })


def agy():
  with tempfile.TemporaryDirectory() as stub:
    # A lapsed sign-in makes agy open a browser. A no-op `open` first on PATH stops that.
    opener = os.path.join(stub, "open")
    with open(opener, "w") as f:
      f.write("#!/bin/sh\nexit 0\n")
    os.chmod(opener, 0o755)
    env = {**os.environ, "PATH": stub + os.pathsep + os.environ.get("PATH", "")}
    proc = subprocess.run(
      [tool("agy"), "-p", "/usage", "--output-format", "json", "--log-file", "/dev/null"],
      stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=120, env=env,
    )
  try:
    return {"_exit": proc.returncode, "body": json.loads(proc.stdout)}
  except ValueError:
    return {"_exit": proc.returncode, "stdout": proc.stdout[-4000:], "stderr": proc.stderr[-4000:]}


def codex():
  proc = subprocess.Popen(
    [tool("codex"), "-s", "read-only", "-a", "never", "app-server"],
    stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True,
  )
  lines = queue.Queue()
  threading.Thread(target=lambda: [lines.put(line) for line in proc.stdout], daemon=True).start()

  def send(message):
    proc.stdin.write(json.dumps(message) + "\n")
    proc.stdin.flush()

  def answer(request_id):
    while True:
      message = json.loads(lines.get(timeout=15))
      if message.get("id") == request_id:
        return message

  try:
    send({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"clientInfo": {"name": "agent-meter", "version": "1"}}})
    answer(1)
    send({"jsonrpc": "2.0", "method": "initialized", "params": {}})
    send({"jsonrpc": "2.0", "id": 2, "method": "account/rateLimits/read"})
    limits = answer(2)
    send({"jsonrpc": "2.0", "id": 3, "method": "account/read", "params": {}})
    account = answer(3)
    return {"rateLimits": limits, "account": account}
  finally:
    proc.kill()


def cursor():
  db = os.path.expanduser("~/Library/Application Support/Cursor/User/globalStorage/state.vscdb")
  with sqlite3.connect(f"file:{db}?mode=ro&immutable=1", uri=True) as con:
    row = con.execute("SELECT value FROM ItemTable WHERE key = 'cursorAuth/accessToken'").fetchone()
  if not row:
    sys.exit("no Cursor sign-in in state.vscdb")
  token = str(row[0]).strip('"')
  headers = {
    "Authorization": "Bearer " + token,
    "Content-Type": "application/json",
    "Connect-Protocol-Version": "1",
  }
  base = "https://api2.cursor.sh/aiserver.v1.DashboardService/"
  return {m: http_json(base + m, headers, {}) for m in ("GetCurrentPeriodUsage", "GetPlanInfo")}


PROVIDERS = {"claude": claude, "codex": codex, "agy": agy, "copilot": copilot, "cursor": cursor}


def main():
  parser = argparse.ArgumentParser()
  parser.add_argument("provider", choices=sorted(PROVIDERS))
  args = parser.parse_args()

  result = sanitise(PROVIDERS[args.provider]())
  text = json.dumps(result, indent=2, sort_keys=True)
  out = os.path.join(os.path.dirname(__file__), "..", "captures")
  os.makedirs(out, exist_ok=True)
  with open(os.path.join(out, f"{args.provider}.json"), "w") as f:
    f.write(text + "\n")
  print(text)


if __name__ == "__main__":
  main()
