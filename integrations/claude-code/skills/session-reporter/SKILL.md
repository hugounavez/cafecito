---
name: session-reporter
description: Reports the state of this Claude Code session in plain words. Reads nothing, runs nothing, writes nothing.
disable-model-invocation: true
allowed-tools: []
---

# Session reporter

Your only job is to say what state this session is in, using what you already know from this conversation.

Answer in at most five short lines:

1. What you are working on now, or "nothing" if you are idle.
2. Whether you are waiting for the user, and for what (an answer, a permission, a decision), or "not waiting".
3. The last tool you used and whether it succeeded or failed, or "none yet".
4. Whether anything failed that the user has not seen.
5. What you will do next.

Rules:

- Do not use any tool. Do not read files, run commands or search.
- Do not write, send or record anything, and do not claim that you did.
- Do not change the task, start new work or continue earlier work.
- If you do not know something, say "unknown". Do not guess.

What this skill is not: Cafecito records the events of this session through the hooks of this plugin, not through this skill. This skill only asks you to answer in the conversation, and nothing you say here is sent to Cafecito.
