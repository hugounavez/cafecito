#!/bin/sh
cat >/dev/null
[ -n "$CAFECITO_EVENT_FILE" ] || exit 0
printf '{"kind":"%s","timestamp":%s}\n' "$1" "$(date +%s)" >>"$CAFECITO_EVENT_FILE" || exit 1
