#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
#
# The lock code used by fw.sh and powerctl.sh, each with its own lock file
# (powerctl holds its lock while it runs fw.sh). Sourced, not run.
#
#   cw_lock LOCKFILE DEFAULT_WAIT WHAT
#
# LOCKFILE.d is a permanent registry, NOT the lock itself. Never remove it:
# a delayed rmdir of an old empty lock can otherwise delete a new lock between
# its mkdir and publication of its owner.
#
# Lamport's bakery protocol: register a unique own.<pid>.<nonce> directory
# (choosing), then atomically publish a ticket one greater than any observed
# ticket. Wait for choosing participants and smaller (ticket, pid) pairs.
# A later entrant either appears in our wait scan or observes our published
# ticket and waits behind us. Each process writes/removes only its own slot;
# dead slots may be collected, but their unique names are never reused.
# (flock and lock(1) are not used: both can outlive a killed holder through a
# child process.)
#
# The wait is bounded (CLASHWRT_LOCK_WAIT seconds, else DEFAULT_WAIT) and a
# caller that cannot get the lock fails through die(), which the caller must
# define. The participant goes away on exit or on HUP/INT/TERM; an empty
# registry is normal. Do not mix this protocol with the old mkdir lock while
# operations from the old version are still running.

cw_unlock() {
	[ -n "${CW_LOCKDIR:-}" ] || return 0
	rm -f "$CW_LOCKDIR/ticket" "$CW_LOCKDIR/ticket.new"
	rmdir "$CW_LOCKDIR" 2>/dev/null
	CW_LOCKDIR=""
	return 0
}

cw_lock() {
	local base="$1" wait_s="${CLASHWRT_LOCK_WAIT:-$2}" what="$3" i=0 f pid n ticket=1 blocked
	case "$wait_s" in ''|*[!0-9]*) wait_s="$2" ;; esac
	[ -z "${CW_LOCKDIR:-}" ] || die "lock already held"
	mkdir -p "$base.d" 2>/dev/null || die "cannot create lock registry"
	CW_LOCKDIR="$(mktemp -d "$base.d/own.$$.XXXXXX")" || die "cannot register lock participant"
	trap cw_unlock EXIT
	trap 'exit 1' HUP INT TERM

	for f in "$base.d"/own.*/ticket; do
		n="$(cat "$f" 2>/dev/null)"
		case "$n" in ''|*[!0-9]*) continue ;; esac
		[ "$n" -lt "$ticket" ] || ticket=$((n + 1))
	done
	printf '%s\n' "$ticket" > "$CW_LOCKDIR/ticket.new" &&
		mv "$CW_LOCKDIR/ticket.new" "$CW_LOCKDIR/ticket" || die "cannot publish lock ticket"

	while :; do
		blocked=0
		for f in "$base.d"/own.*; do
			[ "$f" != "$CW_LOCKDIR" ] && [ -e "$f" ] || continue
			pid="${f##*/own.}"; pid="${pid%%.*}"
			case "$pid" in ''|*[!0-9]*) continue ;; esac
			if ! kill -0 "$pid" 2>/dev/null; then
				if [ -d "$f" ]; then
					rm -f "$f/ticket" "$f/ticket.new"
					rmdir "$f" 2>/dev/null
				else
					# A dead owner's marker from the old protocol.
					rm -f "$f"
				fi
				continue
			fi
			n="$(cat "$f/ticket" 2>/dev/null)"
			[ -e "$f" ] || continue
			case "$n" in
			''|*[!0-9]*) blocked=1 ;; # still choosing (or a legacy live owner)
			*) if [ "$n" -lt "$ticket" ] || { [ "$n" -eq "$ticket" ] && [ "$pid" -lt "$$" ]; }; then
				blocked=1
			fi ;;
			esac
		done
		[ "$blocked" = 1 ] || return 0
		[ "$i" -lt "$wait_s" ] || die "busy: another clashwrt $what operation held the lock for ${wait_s}s"
		sleep 1
		i=$((i + 1))
	done
}
