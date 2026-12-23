#!/usr/bin/env python3
"""Create namespaced Django secrets using RDS credentials; do not print them."""
import base64
import json
import os
import secrets
import subprocess

NAMESPACE = 'final-project'
SECRET = 'django-app-secrets'


def read(*cmd):
    return subprocess.check_output(cmd, text=True).strip()


def apply(obj):
    subprocess.run(['kubectl', 'apply', '--server-side', '--field-manager=final-project-bootstrap', '-f', '-'], input=json.dumps(obj), text=True, check=True)


outputs = json.loads(read('terraform', 'output', '-json'))
cluster = outputs['cluster_name']['value']
context = read('kubectl', 'config', 'current-context')
if not context.endswith('/' + cluster) and context != cluster:
    raise SystemExit(f'Wrong Kubernetes context: {context}. Expected {cluster}.')
arn = outputs.get('master_secret_arn', {}).get('value')
if arn:
    raw = read('aws', 'secretsmanager', 'get-secret-value', '--secret-id', arn,
               '--region', outputs['aws_region']['value'], '--query', 'SecretString', '--output', 'text')
    creds = json.loads(raw)
    password = creds['password']
    if creds['username'] != outputs['database_user']['value']:
        raise SystemExit('RDS master username does not match configuration.')
else:
    password = os.environ.get('TF_VAR_master_password')
    if not password:
        raise SystemExit('No managed secret; supply TF_VAR_master_password privately in this shell.')
apply({'apiVersion': 'v1', 'kind': 'Namespace', 'metadata': {'name': NAMESPACE}})
existing = read('kubectl', '-n', NAMESPACE, 'get', 'secret', SECRET, '--ignore-not-found', '-o', 'json')
key = secrets.token_urlsafe(48)
if existing:
    previous = json.loads(existing).get('data', {}).get('DJANGO_SECRET_KEY')
    if previous:
        key = base64.b64decode(previous).decode()
# data instead of stringData for reliable server-side apply; encoded values never logged.
values = {'DJANGO_SECRET_KEY': key, 'POSTGRES_PASSWORD': password}
apply({'apiVersion': 'v1', 'kind': 'Secret', 'metadata': {'name': SECRET, 'namespace': NAMESPACE},
       'type': 'Opaque', 'data': {k: base64.b64encode(v.encode()).decode() for k, v in values.items()}})
print('Application credentials prepared (values not printed).')
