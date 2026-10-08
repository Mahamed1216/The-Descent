#!/bin/sh
# A dump of the beta's database every BACKUP_EVERY_SECONDS (a day by default), kept for
# BACKUP_KEEP_DAYS days in the `backups` volume (decision 0062). Written to a partial file first
# and renamed once whole, so a dump cut off half way is never mistaken for a good one.
#
#   sh /backup.sh           dump now, then every BACKUP_EVERY_SECONDS, for ever
#   sh /backup.sh --once    dump now, and stop: before an upgrade, or to test a restore
#
# Restoring one is in docs/BETA_LAUNCH.md. Copying them off the server is the owner's to arrange:
# a backup kept only beside what it backs up is lost with it.

set -eu
keep="${BACKUP_KEEP_DAYS:-14}"
every="${BACKUP_EVERY_SECONDS:-86400}"

dump() {
	stamp="$(date -u +%Y%m%d-%H%M%S)"
	target="/backups/descent-${stamp}.dump"
	if pg_dump --format=custom --file="${target}.partial"; then
		mv "${target}.partial" "${target}"
		echo "backup: wrote ${target}"
	else
		rm -f "${target}.partial"
		echo "backup: pg_dump failed; trying again next time" >&2
		return 1
	fi
	find /backups -name 'descent-*.dump' -mtime +"${keep}" -delete
}

if [ "${1:-}" = "--once" ]; then
	dump
	exit $?
fi

while true; do
	dump || true
	sleep "${every}"
done
