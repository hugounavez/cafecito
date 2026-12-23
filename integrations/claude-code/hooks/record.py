#!/usr/bin/env python3

import json
import os
import re
import sys
import time
from datetime import datetime, timezone
from pathlib import Path


def report(message):
    print(f"CafecitoRecorder: {message}", file=sys.stderr)


def field(payload, key, expected_type=str):
    value = payload.get(key)
    if expected_type is int and type(value) is float and value.is_integer():
        value = int(value)
    if type(value) is not expected_type:
        return None
    if expected_type is str:
        try:
            value.encode("utf-8")
        except UnicodeEncodeError:
            return None
    if expected_type is int and not -(2**63) <= value < 2**63:
        return None
    return value


def without_none(fields):
    return {key: value for key, value in fields.items() if value is not None}


def cut(text):
    return text[:2000] if text is not None else None


def reject_constant(value):
    raise ValueError(f"Invalid JSON constant: {value}")


def parse_payload(raw):
    try:
        payload = json.loads(raw, parse_constant=reject_constant)
        if isinstance(payload, dict):
            return payload
    except (OSError, ValueError, RecursionError):
        pass
    report("the hook payload is not readable, recording the event without it")
    return {}


def exit_status(payload, kind):
    if kind != "tool_failed" or field(payload, "tool_name") != "Bash":
        return None
    error = field(payload, "error")
    if error is None:
        return None
    match = re.match(r"Exit code ([0-9]+)", error)
    if match is None:
        return None
    digits = match[1].lstrip("0") or "0"
    if len(digits) > 19:
        return None
    status = int(digits)
    return status if status < 2**63 else None


def event_detail(payload, kind, mode, tool_input, is_agent_call):
    status = exit_status(payload, kind)
    if mode == "metadata":
        return without_none({"exit_status": status}) or None

    paths = [
        cut(value)
        for key in ("file_path", "notebook_path", "path")
        if (value := field(tool_input, key)) is not None
    ]
    prompt = field(payload, "prompt")
    if prompt is None and is_agent_call:
        prompt = field(tool_input, "prompt")
    return without_none({
        "command": cut(field(tool_input, "command")),
        "error": cut(field(payload, "error")),
        "exit_status": status,
        "paths": paths or None,
        "prompt": cut(prompt),
        "result": cut(field(payload, "last_assistant_message"))
        if kind == "subagent_stopped" else None,
    }) or None


def make_event(payload, kind, mode, timestamp):
    tool_input = field(payload, "tool_input", dict) or {}
    tool_response = field(payload, "tool_response", dict) or {}
    is_agent_call = field(payload, "tool_name") == "Agent"
    return without_none({
        "timestamp": timestamp,
        "kind": kind,
        "session_id": field(payload, "session_id"),
        "tool_name": field(payload, "tool_name"),
        "tool_use_id": field(payload, "tool_use_id"),
        "detail": event_detail(payload, kind, mode, tool_input, is_agent_call),
        "agent_id": field(payload, "agent_id"),
        "duration_ms": field(payload, "duration_ms", int),
        "is_interrupt": field(payload, "is_interrupt", bool),
        "notification_type": field(payload, "notification_type"),
        "agent_type": field(payload, "agent_type"),
        "spawned_agent_id": field(tool_response, "agentId") if is_agent_call else None,
        "spawned_agent_type": field(tool_input, "subagent_type") if is_agent_call else None,
        "capture_mode": mode,
    })


def append_event(path, event):
    line = (json.dumps(event, sort_keys=True, separators=(",", ":")) + "\n").encode("utf-8")
    fd = os.open(path, os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)
    try:
        if os.write(fd, line) != len(line):
            raise OSError("short write")
    finally:
        os.close(fd)


def main():
    raw = sys.stdin.buffer.read()
    path = os.environ.get("CAFECITO_EVENT_FILE")
    if not path:
        return 0
    if len(sys.argv) != 2:
        report("expected one event kind")
        return 0

    try:
        mode = Path(path).with_suffix(".capture").read_bytes().decode("utf-8")
        if mode not in ("full", "metadata", "off"):
            raise ValueError("invalid capture mode")
    except (OSError, ValueError) as error:
        report(f"cannot read the capture mode, nothing recorded: {error}")
        return 1
    if mode == "off":
        return 0

    event = make_event(parse_payload(raw), sys.argv[1], mode, time.time())
    try:
        append_event(path, event)
    except OSError as error:
        report(f"cannot write the event: {error}")
        try:
            failure = Path(path).with_suffix(".failure")
            detail = " ".join(str(error).splitlines())[:300]
            line = f"{datetime.now(timezone.utc).isoformat()} {detail}\n"
            fd = os.open(failure, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW | os.O_NONBLOCK, 0o600)
            with os.fdopen(fd, "w", encoding="utf-8", errors="backslashreplace") as stream:
                os.fchmod(stream.fileno(), 0o600)
                stream.write(line)
        except (OSError, ValueError):
            pass
        return 1
    try:
        Path(path).with_suffix(".failure").unlink()
    except (OSError, ValueError):
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
