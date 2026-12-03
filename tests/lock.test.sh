#!/bin/sh
# lock.sh: mutual exclusion, bounded wait, stale-owner takeover, and no lost
# update when many callers race for the same stale lock.
T="$(cd "$(dirname "$0")" && pwd)"
. "$T/lib.sh"
LIB="$T/../clashwrt/files/usr/libexec/clashwrt"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# a pid that is certainly dead
sh -c 'exit 0' & DEAD=$!
wait "$DEAD"

# runs one locked section in a fresh shell: $1 = lock path, $2 = wait, $3 = body
locked() {
	CLASHWRT_LOCK_WAIT="$2" sh -c '
		die() { echo "DIE: $*"; exit 1; }
		. "$1/lock.sh"
		cw_lock "$2" 30 test
		eval "$3"
	' sh "$LIB" "$1" "$3"
}

L="$TMP/a.lock"

out="$(locked "$L" 2 'echo got')"
eq "acquires and runs" "got" "$out"
[ -d "$L.d" ] && [ -z "$(ls -A "$L.d")" ] && pass "released on exit; registry retained" || fail "participant left behind"

# released when the owner is killed by a signal
sh -c '. "$1/lock.sh"; die() { exit 1; }; cw_lock "$2" 30 test; sleep 30' sh "$LIB" "$L" &
HOLDER=$!
sleep 1
[ -n "$(ls -A "$L.d")" ] && pass "held while the owner lives" || fail "not held"
out="$(locked "$L" 1 'echo got')"
case "$out" in "DIE: busy:"*) pass "bounded wait fails with a message" ;; *) fail "wait: '$out'" ;; esac
kill "$HOLDER"; wait "$HOLDER" 2>/dev/null
sleep 1
out="$(locked "$L" 2 'echo got')"
eq "free after the owner was killed" "got" "$out"

# stale owner left by a dead process
rm -rf "$L.d"; mkdir "$L.d"; : > "$L.d/own.$DEAD"
out="$(locked "$L" 2 'echo got')"
eq "takes over a dead owner's lock" "got" "$out"

# An empty registry is free immediately, not a nameless lock to time out.
rm -rf "$L.d"; mkdir "$L.d"
out="$(locked "$L" 0 'echo got')"
eq "empty registry needs no stale timeout" "got" "$out"

# A killed participant can leave a slot before or after ticket publication.
mkdir "$L.d/own.$DEAD.choosing" "$L.d/own.$DEAD.published"
echo 7 > "$L.d/own.$DEAD.published/ticket"
out="$(locked "$L" 2 'echo got')"
eq "takes over dead choosing and published participants" "got" "$out"

# a live owner's lock must survive any number of stale-looking observers
rm -rf "$L.d"; mkdir "$L.d"; : > "$L.d/own.$DEAD"
echo 0 > "$TMP/counter"
workers=""
for n in 1 2 3 4 5 6 7 8 9 10 11 12; do
	locked "$L" 30 '
		v="$(cat '"$TMP"'/counter)"
		sleep 0.05
		echo $((v + 1)) > '"$TMP"'/counter
	' >/dev/null &
	workers="$workers $!"
done
for worker in $workers; do
	wait "$worker" || fail "racer failed"
done
eq "12 racers over a stale lock lose no update" "12" "$(cat "$TMP/counter")"
[ -z "$(ls -A "$L.d")" ] && pass "no participant left after the race" || fail "participant left after the race"

# Pause ticket publication: another process must wait, not delete the slot
# as an apparently nameless lock. No test hooks are needed in production.
sh -c '
	die() { exit 1; }
	. "$1/lock.sh"
	# Save the synchronization paths outside the mv positional parameters.
	ready="$3"; resume="$4"
	mv() {
		: > "$ready"
		while [ ! -e "$resume" ]; do sleep 0.02; done
		command mv "$@"
	}
	cw_lock "$2" 30 test
	echo 1 > "$5"
' sh "$LIB" "$L" "$TMP/ready" "$TMP/resume" "$TMP/published" &
HOLDER=$!
i=0
while [ ! -e "$TMP/ready" ] && [ "$i" -lt 200 ]; do sleep 0.02; i=$((i + 1)); done
if [ -e "$TMP/ready" ]; then
	out="$(locked "$L" 1 'echo got')"
	case "$out" in "DIE: busy:"*) pass "a live choosing participant cannot be stolen" ;; *) fail "choosing wait: '$out'" ;; esac
else
	fail "ticket publication did not start"
fi
: > "$TMP/resume"
wait "$HOLDER" || fail "paused holder failed"
eq "choosing participant eventually acquires" "1" "$(cat "$TMP/published")"
out="$(locked "$L" 2 'echo got')"
eq "timeout cleans up the waiting participant" "got" "$out"

finish
