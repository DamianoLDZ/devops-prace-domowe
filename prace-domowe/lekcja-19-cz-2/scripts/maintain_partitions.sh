#!/bin/bash
set -euo pipefail

PGPASSWORD="$(sudo grep '^ADMIN_PASSWORD=' /etc/patroni/credentials.env | cut -d= -f2-)"

export PGPASSWORD

psql -h 127.0.0.1 -p 5000 -U admin -d sklep_test \
    -v ON_ERROR_STOP=1 \
    -c "SELECT maintain_event_partitions();" \
    -c "SELECT drop_old_event_partitions();"
