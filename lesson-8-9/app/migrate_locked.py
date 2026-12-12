import os
import django

os.environ.setdefault("DJANGO_SETTINGS_MODULE", "config.settings")
django.setup()
from django.core.management import call_command
from django.db import connection

# Serialize initialization even when HPA or a rollout starts multiple pods.
with connection.cursor() as cursor:
    cursor.execute("SELECT pg_advisory_lock(17007)")
    try:
        call_command("migrate", interactive=False)
    finally:
        cursor.execute("SELECT pg_advisory_unlock(17007)")
