#!/usr/bin/env python3
"""Fixed-namespace Object Storage journal; socket requests never receive cloud credentials."""
import argparse
import datetime as dt
import json
import os
import re
import sys
import time
import uuid

PREFIX = 'doggy-erasure/'
COVERAGE = 'doggy-erasure-metadata/coverage.json'
LIMIT = 1_048_576
IMAGE = re.compile(r'(?:u[0-9]+_)?[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\.(?:jpg|png|webp)')


def client():
    import boto3
    from botocore.config import Config
    return boto3.client('s3', endpoint_url='https://kr.object.ncloudstorage.com', region_name='kr-standard',
                        aws_access_key_id=os.environ['DOGGY_OBJECT_ACCESS_KEY'],
                        aws_secret_access_key=os.environ['DOGGY_OBJECT_SECRET_KEY'],
                        config=Config(signature_version='s3v4', connect_timeout=2, read_timeout=3,
                                      retries={'total_max_attempts': 1}, s3={'addressing_style': 'path'}))


def encoded(value):
    return json.dumps(value, sort_keys=True, separators=(',', ':')).encode()


def validate(record):
    if set(record) != {'eventId', 'userId', 'createdMicros', 'requestedAt', 'householdId', 'successorId', 'successorCreatedMicros', 'imageFiles'}:
        raise ValueError('Invalid record fields')
    if str(uuid.UUID(record['eventId'])) != record['eventId']:
        raise ValueError('Invalid event ID')
    for name in ('userId', 'createdMicros', 'householdId', 'successorId', 'successorCreatedMicros'):
        value = record[name]
        if value is None and name not in ('userId', 'createdMicros'):
            continue
        if type(value) is not int or value <= 0:
            raise ValueError('Invalid identity')
    if (record['successorId'] is None) != (record['successorCreatedMicros'] is None):
        raise ValueError('Invalid successor')
    if record['successorId'] is not None and (record['householdId'] is None or record['successorId'] == record['userId']):
        raise ValueError('Invalid household')
    timestamp = dt.datetime.fromisoformat(record['requestedAt'].replace('Z', '+00:00'))
    if timestamp.tzinfo is None:
        raise ValueError('Timestamp needs timezone')
    files = record['imageFiles']
    if not isinstance(files, list) or len(files) > 10_000 or any(
            not isinstance(name, str) or not IMAGE.fullmatch(name)
            or (name.startswith('u') and not name.startswith(f"u{record['userId']}_")) for name in files):
        raise ValueError('Invalid image filenames')
    return record


def read(s3, bucket, key):
    try:
        response = s3.get_object(Bucket=bucket, Key=key)
        body = response['Body'].read(LIMIT + 1)
        if len(body) > LIMIT:
            raise ValueError('Journal too large')
        return json.loads(body)
    except Exception as error:
        if getattr(error, 'response', {}).get('Error', {}).get('Code') in ('NoSuchKey', '404'):
            return None
        raise


def write_once(s3, bucket, key, value):
    existing = read(s3, bucket, key)
    if existing is not None:
        if existing != value:
            raise ValueError('Conflicting journal object')
        return
    s3.put_object(Bucket=bucket, Key=key, Body=encoded(value), ContentType='application/json')
    if read(s3, bucket, key) != value:
        raise ValueError('Journal verification failed')


def handle(s3, bucket, request):
    if set(request) != {'operation', 'record'} or request['operation'] not in ('prepare', 'commit', 'cancel'):
        raise ValueError('Invalid operation')
    record = validate(request['record'])
    if read(s3, bucket, COVERAGE) is None:
        raise ValueError('Journal coverage not initialized')
    folder = PREFIX + record['eventId'] + '/'
    operation = request['operation']
    if operation == 'prepare':
        key = folder + 'intent.json'
    else:
        # An uncertain prepare may have failed before writing; cancel still records its outcome.
        if operation == 'commit' and read(s3, bucket, folder + 'intent.json') != record:
            raise ValueError('Missing commit intent')
        key = folder + operation + '.json'
    write_once(s3, bucket, key, record)


def bundle(s3, bucket):
    events = {}
    for page in s3.get_paginator('list_objects_v2').paginate(Bucket=bucket, Prefix=PREFIX):
        for item in page.get('Contents', []):
            match = re.fullmatch(PREFIX + r'([0-9a-f-]{36})/(intent|commit|cancel)\.json', item['Key'])
            if not match:
                raise ValueError('Unknown journal object')
            record = validate(read(s3, bucket, item['Key']))
            if record['eventId'] != match[1]:
                raise ValueError('Journal identity mismatch')
            events.setdefault(match[1], {})[match[2]] = record
    records = []
    for states in events.values():
        if 'cancel' in states and 'commit' not in states:
            if 'intent' in states and states['intent'] != states['cancel']:
                raise ValueError('Cancel mismatch')
            continue
        if set(states) != {'intent', 'commit'} or states['intent'] != states['commit']:
            raise ValueError('Unresolved erasure; restore blocked')
        records.append(states['commit'])
    return sorted(records, key=lambda record: (record['requestedAt'], record['eventId']))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--initialize', action='store_true')
    args = parser.parse_args()
    s3, bucket = client(), os.environ['DOGGY_OBJECT_BUCKET']
    if args.initialize:
        if read(s3, bucket, COVERAGE) is None:
            write_once(s3, bucket, COVERAGE, {'since': dt.datetime.now(dt.timezone.utc).isoformat()})
        print('erasure_coverage=initialized')
        return
    started = time.monotonic()
    failed = False
    try:
        request = sys.stdin.buffer.readline(LIMIT + 2)
        if len(request) > LIMIT + 1 or not request.endswith(b'\n'):
            raise ValueError('Invalid request size')
        handle(s3, bucket, json.loads(request))
    except Exception as error:
        failed = True
        print('erasure_journal_error=' + type(error).__name__, file=sys.stderr)
    finally:
        print('erasure_journal_ms=' + str(round((time.monotonic() - started) * 1000)), file=sys.stderr)
    try:
        print(json.dumps({'ok': not failed}), flush=True)
    except BrokenPipeError:
        os._exit(1 if failed else 0)
    if failed:
        raise SystemExit(1)



if __name__ == '__main__':
    main()
