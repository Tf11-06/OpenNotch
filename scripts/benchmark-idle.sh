#!/bin/bash
# Measures a running notch app's idle cost: exact CPU time used over a window, wake-ups, and memory.
# Usage: bash scripts/benchmark-idle.sh [process-name] [seconds]
# Leave the pointer away from the notch and the panel closed while it runs.
set -euo pipefail
NAME="${1:-OpenNotch}"
SECONDS_TO_WATCH="${2:-60}"
# The app is the process with no arguments; `OpenNotch --agent-hook` helpers share its name.
PID="$(pgrep -f "MacOS/$NAME\$" | head -1 || true)"
[[ -n "$PID" ]] || PID="$(pgrep -x "$NAME" | head -1 || true)"
[[ -n "$PID" ]] || { echo "$NAME is not running."; exit 1; }

# ps prints CPU time as M:SS.cc or H:MM:SS.cc
cpu_seconds() { ps -o time= -p "$1" | awk -F: '{ if (NF==3) print $1*3600+$2*60+$3; else print $1*60+$2 }'; }
wakeups() { top -l 1 -pid "$1" -stats pid,idlew 2>/dev/null | awk -v p="$1" '$1==p {print $2}'; }

# Helpers the app runs (the Now Playing adapter and its shell) count toward its cost too.
descendants() { local kids; kids="$(pgrep -P "$1" || true)"; for k in $kids; do echo "$k"; descendants "$k"; done; }
helpers_cpu() { local total=0; for p in $(descendants "$PID"); do total="$(awk -v a="$total" -v b="$(cpu_seconds "$p" 2>/dev/null || echo 0)" 'BEGIN{print a+b}')"; done; echo "$total"; }

start_cpu="$(cpu_seconds "$PID")"; start_wake="$(wakeups "$PID")"; start_helpers="$(helpers_cpu)"
sleep "$SECONDS_TO_WATCH"
end_cpu="$(cpu_seconds "$PID")"; end_wake="$(wakeups "$PID")"; end_helpers="$(helpers_cpu)"

footprint="$(footprint "$PID" 2>/dev/null | sed -nE 's/.*Footprint: ([0-9.]+ [KMG]B).*/\1/p' | head -1)"
awk -v n="$NAME" -v s="$start_cpu" -v e="$end_cpu" -v t="$SECONDS_TO_WATCH" -v w0="$start_wake" -v w1="$end_wake" -v f="$footprint" -v h0="$start_helpers" -v h1="$end_helpers" 'BEGIN {
    printf "%s over %ds: CPU %.2f%% (%.2fs CPU time)", n, t, (e-s)/t*100, e-s
    if (w0 != "" && w1 != "") printf ", idle wake-ups %.1f/s", (w1-w0)/t
    printf ", memory footprint %s, helpers CPU %.2f%%\n", f, (h1-h0)/t*100
}'
