#!/usr/bin/env bash
set -euo pipefail

BACKUP_ROOT=/var/backups/doggy
IMAGE_DIR=/var/doggy/images
umask 077
exec 9>/run/lock/doggy-backup.lock
flock -x 9
STAMP=$(TZ=Asia/Seoul date +%Y%m%d-%H%M%S)
DEST="$BACKUP_ROOT/$STAMP"

mkdir -p "$DEST"
chmod 700 "$BACKUP_ROOT" "$DEST"

DB_NAME=$(python3 - <<'PY'
from pathlib import Path
from urllib.parse import urlparse
values = {}
for line in Path("/app/.env").read_text().splitlines():
    if "=" in line and not line.strip().startswith("#"):
        k, v = line.split("=", 1)
        values[k] = v
url = values.get("DB_URL") or values.get("SPRING_DATASOURCE_URL", "")
if url.startswith("jdbc:"):
    url = url[5:]
print(urlparse(url).path.lstrip("/"))
PY
)

if [[ -z "$DB_NAME" ]]; then
  echo "DB name could not be resolved" >&2
  exit 1
fi

sudo -u postgres pg_dump -Fc -Z 9 --exclude-table-data=public.account_erasure_events --exclude-table-data=public.oauth_provider_tokens -d "$DB_NAME" > "$DEST/postgres.dump"
test -s "$DEST/postgres.dump"
pg_restore --list "$DEST/postgres.dump" > /dev/null

if [[ -d "$IMAGE_DIR" ]]; then
  tar -C "$IMAGE_DIR" -czf "$DEST/images.tar.gz" .
else
  tar -czf "$DEST/images.tar.gz" --files-from /dev/null
fi
test -s "$DEST/images.tar.gz"
tar -tzf "$DEST/images.tar.gz" > /dev/null

python3 - "$DEST/backup.json" <<'PYMETA'
import datetime, json, sys
from pathlib import Path
Path(sys.argv[1]).write_text(json.dumps({"createdAt": datetime.datetime.now(datetime.timezone.utc).isoformat()}))
PYMETA
(cd "$DEST" && sha256sum postgres.dump images.tar.gz backup.json > SHA256SUMS)
(cd "$DEST" && sha256sum -c SHA256SUMS > /dev/null)
if [[ -f /etc/doggy-backup-object-storage.env ]]; then
  set -a
  source /etc/doggy-backup-object-storage.env
  set +a
  python3 /usr/local/sbin/doggy-upload-backup "$DEST"
else
  echo "offsite_upload=not_configured"
fi
ln -sfn "$DEST" "$BACKUP_ROOT/latest"

echo "backup_dir=$DEST"
echo "db_dump=$(du -h "$DEST/postgres.dump" | awk '{print $1}')"
echo "images_archive=$(du -h "$DEST/images.tar.gz" | awk '{print $1}')"
