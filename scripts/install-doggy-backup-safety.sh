#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
for name in doggy-erasure-journal doggy-prune-backups doggy-restore doggy-upload-backup; do
  install -o root -g root -m 0755 "$name.py" "/usr/local/sbin/$name"
done
install -o root -g root -m 0755 doggy-backup.sh /usr/local/sbin/doggy-backup
install -o root -g root -m 0644 doggy-erasure-journal.socket doggy-erasure-journal@.service doggy-prune-backups.service doggy-prune-backups.timer /etc/systemd/system/
getent passwd doggy-erasure >/dev/null || useradd --system --no-create-home --shell /usr/sbin/nologin doggy-erasure
install -d -o root -g root -m 0700 /var/lib/doggy-restore
install -d -o doggy -g doggy -m 0700 /var/doggy/private
install -o root -g root -m 0644 doggy-restore-guard.conf /etc/systemd/system/doggy.service.d/30-restore-guard.conf
set -a
. /etc/doggy-backup-object-storage.env
set +a
/usr/local/sbin/doggy-erasure-journal --initialize
systemctl daemon-reload
systemctl enable --now doggy-erasure-journal.socket
systemctl enable --now doggy-prune-backups.timer
/usr/local/sbin/doggy-prune-backups
systemctl is-active doggy-erasure-journal.socket doggy-prune-backups.timer
