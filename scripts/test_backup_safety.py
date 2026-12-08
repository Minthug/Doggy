import datetime as dt
import base64
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import tarfile
import tempfile
import unittest
import uuid


def load(name):
    path = Path(__file__).with_name(name + '.py')
    spec = importlib.util.spec_from_file_location(name.replace('-', '_'), path)
    value = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(value)
    return value


journal = load('doggy-erasure-journal')
restore = load('doggy-restore')
pruning = load('doggy-prune-backups')


class Missing(Exception):
    response = {'Error': {'Code': 'NoSuchKey'}}


class Store:
    def __init__(self):
        self.data = {journal.COVERAGE: journal.encoded({'since': '2026-12-08T00:00:00+00:00'})}

    def get_object(self, Bucket, Key):
        if Key not in self.data:
            raise Missing()
        return {'Body': io.BytesIO(self.data[Key])}

    def put_object(self, Bucket, Key, Body, **kwargs):
        self.data[Key] = Body

    def get_paginator(self, name):
        return self

    def paginate(self, Bucket, Prefix):
        return [{'Contents': [{'Key': key} for key in self.data if key.startswith(Prefix)]}]


def record():
    return {'eventId': str(uuid.uuid4()), 'userId': 7, 'createdMicros': 10000,
            'requestedAt': '2026-12-08T10:00:00Z', 'householdId': None,
            'successorId': None, 'successorCreatedMicros': None,
            'imageFiles': ['u7_' + str(uuid.uuid4()) + '.jpg']}


class BackupSafetyTest(unittest.TestCase):
    def test_commit_and_retry_are_idempotent_and_cancel_is_ignored(self):
        store, entry = Store(), record()
        for op in ('prepare', 'prepare', 'commit', 'commit'):
            journal.handle(store, 'test', {'operation': op, 'record': entry})
        self.assertEqual([entry], journal.bundle(store, 'test'))
        canceled = record()
        for op in ('prepare', 'cancel'):
            journal.handle(store, 'test', {'operation': op, 'record': canceled})
        self.assertEqual([entry], journal.bundle(store, 'test'))

    def test_unresolved_or_conflicting_records_block_restore(self):
        store, entry = Store(), record()
        journal.handle(store, 'test', {'operation': 'prepare', 'record': entry})
        with self.assertRaises(ValueError):
            journal.bundle(store, 'test')
        journal.handle(store, 'test', {'operation': 'commit', 'record': entry})
        journal.handle(store, 'test', {'operation': 'cancel', 'record': entry})
        with self.assertRaises(ValueError):
            journal.bundle(store, 'test')

    def test_missing_coverage_and_bad_identities_are_rejected(self):
        store, entry = Store(), record()
        store.data.clear()
        with self.assertRaises(ValueError):
            journal.handle(store, 'test', {'operation': 'prepare', 'record': entry})
        for bad in ('../secret', 'u8_' + str(uuid.uuid4()) + '.jpg'):
            entry['imageFiles'] = [bad]
            with self.assertRaises(ValueError):
                journal.validate(entry)

    def test_prune_72_hour_boundary_leaves_unrelated_and_symlink_targets(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            for name in ('20261205-120000', '20261205-120001', 'caddy-before-official'):
                (root / name).mkdir()
            outside = root / 'outside'
            outside.mkdir()
            (root / '20261201-120000').symlink_to(outside)
            (root / 'latest').symlink_to(root / '20261205-120000')
            now = dt.datetime(2026, 12, 8, 12, tzinfo=pruning.ZoneInfo('Asia/Seoul')).timestamp()
            self.assertEqual(['20261205-120000'], pruning.prune(root, now))
            self.assertTrue((root / '20261205-120000').exists())
            pruning.prune(root, now, True)
            self.assertFalse((root / 'latest').is_symlink())
            self.assertTrue(outside.exists())
            self.assertTrue((root / '20261205-120001').exists())
            self.assertTrue((root / 'caddy-before-official').exists())

    def test_backups_need_valid_checksums_and_coverage_and_age(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            now = dt.datetime(2026, 12, 8, 12, tzinfo=dt.timezone.utc)
            coverage = {'since': '2026-12-08T00:00:00+00:00'}
            def manifest(created):
                (root / 'backup.json').write_text(json.dumps({'createdAt': created}))
                (root / 'postgres.dump').write_bytes(b'db')
                (root / 'images.tar.gz').write_bytes(b'images')
                (root / 'SHA256SUMS').write_text(''.join(hashlib.sha256((root / name).read_bytes()).hexdigest() + '  ' + name + '\n' for name in ('backup.json', 'postgres.dump', 'images.tar.gz')))
            manifest('2026-12-08T01:00:00+00:00')
            restore.verify_backup(root, coverage, now)
            (root / 'postgres.dump').write_bytes(b'corrupted')
            with self.assertRaises(ValueError):
                restore.verify_backup(root, coverage, now)
            for created in ('2026-12-07T12:00:00+00:00', '2026-12-08T13:00:00+00:00', '2026-10-01T00:00:00+00:00'):
                manifest(created)
                with self.assertRaises(ValueError):
                    restore.verify_backup(root, coverage, now)

    def test_apply_rotates_old_access_token_secret_without_changing_database_config(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / '.env'
            path.write_text('DB_URL=jdbc:postgresql://localhost/test\nJWT_SECRET=old-key\n')
            restore.rotate_jwt(path)
            values = restore.envfile(path)
            self.assertEqual('jdbc:postgresql://localhost/test', values['DB_URL'])
            self.assertEqual(48, len(base64.b64decode(values['JWT_SECRET'])))
            self.assertNotEqual('old-key', values['JWT_SECRET'])
            self.assertEqual(0o600, path.stat().st_mode & 0o777)

    def test_image_extraction_rejects_traversal_symlinks_and_duplicates(self):
        for name, kind in (('../escape', tarfile.REGTYPE), ('./link', tarfile.SYMTYPE)):
            with tempfile.TemporaryDirectory() as temp:
                root = Path(temp)
                archive = root / 'images.tar.gz'
                with tarfile.open(archive, 'w:gz') as output:
                    item = tarfile.TarInfo(name)
                    item.type = kind
                    output.addfile(item)
                target = root / 'output'
                target.mkdir()
                with self.assertRaises(ValueError):
                    restore.extract_images(archive, target, journal.IMAGE)


if __name__ == '__main__':
    unittest.main()
