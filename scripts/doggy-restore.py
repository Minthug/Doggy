#!/usr/bin/env python3
"""Restore into an isolated database, reapply erasures, then optionally promote offline."""
import argparse
import base64
import secrets
import datetime as dt
import fcntl
import hashlib
import importlib.util
from importlib.machinery import SourceFileLoader
import json
import os
from pathlib import Path
import pwd
import re
import shutil
import subprocess
import tarfile
import tempfile
import time
from urllib.parse import urlparse
import uuid


def module(name, path):
    spec = importlib.util.spec_from_loader(name, SourceFileLoader(name, str(path)))
    result = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(result)
    return result


def envfile(path):
    values = {}
    for line in path.read_text().splitlines():
        if '=' in line and not line.lstrip().startswith('#'):
            key, value = line.split('=', 1)
            values[key.strip()] = value.strip().strip('\"\'')
    return values


def run(args, **kwargs):
    return subprocess.run(args, check=True, text=True, **kwargs)


def sql(statement, database='postgres'):
    try:
        return run(['runuser', '-u', 'postgres', '--', 'psql', '-X', '-v', 'ON_ERROR_STOP=1', '-At', '-d', database, '-c', statement], capture_output=True).stdout.strip()
    except subprocess.CalledProcessError as error:
        raise RuntimeError('Restore SQL failed: ' + error.stderr.strip()[:500]) from None


def identifier(value):
    if not re.fullmatch(r'[A-Za-z_][A-Za-z0-9_]{0,62}', value):
        raise ValueError('Unsupported PostgreSQL identifier')
    return '"' + value + '"'


def verify_backup(directory, coverage, now):
    expected = {'postgres.dump', 'images.tar.gz', 'backup.json'}
    checksums = {}
    for line in (directory / 'SHA256SUMS').read_text().splitlines():
        match = re.fullmatch(r'([0-9a-f]{64})  ([A-Za-z.]+)', line)
        if not match or match[2] in checksums:
            raise ValueError('Invalid checksum manifest')
        checksums[match[2]] = match[1]
    if set(checksums) != expected:
        raise ValueError('Backup metadata missing; pre-journal backups require manual sanitation')
    for name, digest in checksums.items():
        path = directory / name
        if path.is_symlink() or not path.is_file():
            raise ValueError('Invalid backup file')
        with path.open('rb') as source:
            if hashlib.file_digest(source, 'sha256').hexdigest() != digest:
                raise ValueError('Checksum mismatch')
    created = dt.datetime.fromisoformat(json.loads((directory / 'backup.json').read_text())['createdAt'])
    since = dt.datetime.fromisoformat(coverage['since'])
    if created.tzinfo is None or since.tzinfo is None or created < since or created > now or now - created > dt.timedelta(days=30):
        raise ValueError('Backup outside covered 30-day restore window')
    return created


def extract_images(archive, target, image_pattern):
    with tarfile.open(archive, 'r:gz') as source:
        for item in source:
            name = item.name.removeprefix('./')
            if name in ('', '.') and item.isdir():
                continue
            if not item.isfile() or not image_pattern.fullmatch(name):
                raise ValueError('Unsafe image archive entry')
            destination = target / name
            if destination.exists():
                raise ValueError('Duplicate image archive entry')
            with source.extractfile(item) as content, destination.open('xb') as output:
                shutil.copyfileobj(content, output)
            os.chmod(destination, 0o600)


def rotate_jwt(path):
    lines = [line for line in path.read_text().splitlines() if not line.startswith('JWT_SECRET=')]
    lines.append('JWT_SECRET=' + base64.b64encode(secrets.token_bytes(48)).decode())
    with tempfile.NamedTemporaryFile(mode='w', dir=path.parent, prefix='.restore-env-', delete=False) as output:
        temporary = Path(output.name)
        try:
            output.write('\n'.join(lines) + '\n')
            output.flush()
            os.fsync(output.fileno())
            os.chmod(temporary, 0o600)
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('backup_dir', type=Path)
    parser.add_argument('--apply', action='store_true', help='Stop production and promote only after successful erasure verification')
    args = parser.parse_args()
    if os.geteuid() != 0:
        parser.error('Run as root on the server')
    os.umask(0o077)
    base = Path('/usr/local/sbin')
    journal = module('erasure', base / 'doggy-erasure-journal')
    os.environ.update(envfile(Path('/etc/doggy-backup-object-storage.env')))
    s3, bucket = journal.client(), os.environ['DOGGY_OBJECT_BUCKET']
    coverage = journal.read(s3, bucket, journal.COVERAGE)
    if coverage is None:
        raise ValueError('Missing erasure coverage')
    directory = args.backup_dir.resolve(strict=True)
    verify_backup(directory, coverage, dt.datetime.now(dt.timezone.utc))
    values = envfile(Path('/app/.env'))
    database_url = values.get('DB_URL') or values['SPRING_DATASOURCE_URL']
    database = urlparse(database_url.removeprefix('jdbc:')).path.lstrip('/')
    role = values.get('DB_USERNAME') or values['SPRING_DATASOURCE_USERNAME']
    identifier(database)
    identifier(role)
    # Record a fresh rollback source without nesting the shared backup lock.
    if args.apply:
        run(['/usr/local/sbin/doggy-backup'])
    state = Path('/var/lib/doggy-restore')
    state.mkdir(mode=0o700, exist_ok=True)
    guard = state / 'restore-in-progress'
    if guard.exists():
        raise ValueError('Earlier restore requires operator review; guard is still present')
    lock = open('/run/lock/doggy-backup.lock', 'a')
    fcntl.flock(lock, fcntl.LOCK_EX)
    stage_db = 'doggy_restore_' + uuid.uuid4().hex[:12]
    old_db = 'doggy_before_restore_' + uuid.uuid4().hex[:12]
    stage_root = Path(tempfile.mkdtemp(prefix='doggy-restore-', dir='/var/doggy'))
    stage_images = stage_root / 'images'
    stage_images.mkdir()
    promoted = False
    try:
        if args.apply:
            guard_data = {'database': database, 'stage': stage_db, 'previous': old_db, 'images': str(stage_root)}
            guard.write_text(json.dumps(guard_data))
            run(['systemctl', 'stop', 'doggy'])
        records = journal.bundle(s3, bucket)
        journal_file = stage_root / 'erasures.json'
        journal_file.write_text(json.dumps(records))
        extract_images(directory / 'images.tar.gz', stage_images, journal.IMAGE)
        sql(f'CREATE DATABASE {identifier(stage_db)} OWNER {identifier(role)} TEMPLATE template0')
        # Restore extensions as postgres, then give only this staged schema to the app role.
        with (directory / 'postgres.dump').open('rb') as dump:
            run(['runuser', '-u', 'postgres', '--', 'pg_restore', '--exit-on-error', '--no-owner', '--no-acl',
                 '-d', stage_db], stdin=dump, stdout=subprocess.DEVNULL)
        ownership = sql("SELECT format('ALTER %s %I.%I OWNER TO %I;', CASE c.relkind WHEN 'S' THEN 'SEQUENCE' WHEN 'v' THEN 'VIEW' WHEN 'm' THEN 'MATERIALIZED VIEW' ELSE 'TABLE' END, n.nspname, c.relname, '" + role + "') FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'public' AND c.relkind IN ('r','p','S','v','m') AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.classid = 'pg_class'::regclass AND d.objid = c.oid AND d.deptype = 'e') ORDER BY (c.relkind = 'S')", stage_db)
        if ownership:
            sql(ownership, stage_db)
        sql('ALTER SCHEMA public OWNER TO ' + identifier(role), stage_db)
        account = pwd.getpwnam('doggy')
        for path in (stage_root, *stage_root.rglob('*')):
            os.chown(path, account.pw_uid, account.pw_gid)
        app_env = {**os.environ, **values}
        # Do not let the staged app access cloud credentials or delivery channels.
        for key in list(app_env):
            if key.startswith('DOGGY_OBJECT_'):
                del app_env[key]
        app_env.update(DB_URL='jdbc:postgresql://127.0.0.1:5432/' + stage_db,
                       SPRING_DATASOURCE_URL='jdbc:postgresql://127.0.0.1:5432/' + stage_db,
                       IMAGE_UPLOAD_DIR=str(stage_images), FCM_CREDENTIALS_PATH='/nonexistent-restore-fcm.json',
                       ALERT_DISCORD_WEBHOOK_URL='', FCM_CREDENTIALS_BASE64='', WEATHER_API_KEY='', PORT='0', LOG_FILE=str(stage_root / 'restore.log'))
        with (stage_root / 'process.log').open('w') as log:
            run(['runuser', '-u', 'doggy', '--', 'java', '-Xmx192m', '-jar', '/app/doggy.jar',
                 '--server.address=127.0.0.1', '--server.port=0', '--doggy.restore.erasure=true',
                 '--spring.datasource.url=jdbc:postgresql://127.0.0.1:5432/' + stage_db,
                 '--image.upload.dir=' + str(stage_images),
                 '--logging.file.name=' + str(stage_root / 'restore.log'),
                 '--fcm.credentials-path=file:/nonexistent-restore-fcm.json', '--FCM_CREDENTIALS_BASE64=',
                 '--alert.discord.webhook-url=', '--weather.api.key=',
                 '--doggy.restore.journal=' + str(journal_file), '--batch.kakao.enabled=false',
                 '--batch.public-data.enabled=false', '--weather.marking-rain.enabled=false',
                 '--spring.datasource.hikari.maximum-pool-size=2', '--spring.datasource.hikari.minimum-idle=1'],
                env=app_env, cwd=stage_root, stdout=log, stderr=subprocess.STDOUT, timeout=600)
        if 'restore_erasure=verified records=' + str(len(records)) not in (stage_root / 'process.log').read_text():
            raise RuntimeError('Restore runner did not confirm sanitation')
        print('isolated_restore=verified erasures=' + str(len(records)), flush=True)
        if not args.apply:
            return
        # No production requests have been accepted since the journal snapshot.
        sql(f"SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '{database}' AND pid <> pg_backend_pid()")
        sql(f'ALTER DATABASE {identifier(database)} RENAME TO {identifier(old_db)}')
        sql(f'ALTER DATABASE {identifier(stage_db)} RENAME TO {identifier(database)}')
        image_root = Path('/var/doggy/images')
        old_images = stage_root / 'previous-images'
        image_root.rename(old_images)
        stage_images.rename(image_root)
        promoted = True
        rotate_jwt(Path("/app/.env"))
        guard.unlink()
        run(['systemctl', 'start', 'doggy'])
        import urllib.request
        for attempt in range(30):
            try:
                with urllib.request.urlopen('http://127.0.0.1:8080/actuator/health', timeout=2) as response:
                    if json.load(response).get('status') == 'UP':
                        break
            except Exception:
                pass
            time.sleep(2)
        else:
            guard.write_text(json.dumps({**guard_data, 'error': 'Post-promotion health failed'}))
            run(['systemctl', 'stop', 'doggy'])
            raise RuntimeError('Promoted restore failed health check; service remains blocked')
        sql(f'DROP DATABASE {identifier(old_db)} WITH (FORCE)')
        shutil.rmtree(stage_root)
        print('production_restore=verified')
    finally:
        if not promoted:
            sql(f'DROP DATABASE IF EXISTS {identifier(stage_db)} WITH (FORCE)')
            if not args.apply:
                shutil.rmtree(stage_root)
        lock.close()


if __name__ == '__main__':
    main()
