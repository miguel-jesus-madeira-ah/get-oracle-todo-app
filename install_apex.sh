#!/usr/bin/env bash
# =============================================================================
# install_apex.sh
# Self-contained APEX install used by the `apex-install` compose service.
# Downloads APEX (no Oracle account needed), installs it into FREEPDB1, wires up
# ORDS/REST, and points static assets at Oracle's public CDN.
#
# Idempotent: if APEX is already present it exits immediately, so restarts and
# re-runs are cheap (the ~326 MB download only happens on a truly fresh DB).
# Runs inside the Oracle Free image (has curl + unzip + sqlplus).
# =============================================================================
set -euo pipefail

DB_HOST="${DB_HOST:-oracle}"
DBA="sys/oracle@//${DB_HOST}:1521/FREEPDB1 as sysdba"
DBSYS="system/oracle@//${DB_HOST}:1521/FREEPDB1"
APEX_URL="https://download.oracle.com/otn_software/apex/apex-latest.zip"

echo "[apex] waiting for the database..."
for i in $(seq 1 60); do
  if echo exit | sqlplus -s -L "$DBSYS" >/dev/null 2>&1; then break; fi
  echo "[apex]   db attempt $i"; sleep 10
done

# Already installed? Then there is nothing to do.
if echo "select 'APEXOK' from apex_release where rownum=1;" \
     | sqlplus -s -L "$DBSYS" 2>/dev/null | grep -q APEXOK; then
  echo "[apex] APEX already installed; skipping."
  exit 0
fi

cd /tmp
echo "[apex] downloading APEX (~326 MB)..."
curl -fsSL -o apex.zip "$APEX_URL"
echo "[apex] unzipping..."
unzip -q -o apex.zip
cd /tmp/apex

echo "[apex] installing APEX runtime + dev (apexins.sql; 10-20 min)..."
sqlplus -s "$DBA" @apexins.sql SYSAUX SYSAUX TEMP /i/

echo "[apex] configuring RESTful Services users (optional; not needed for the UI)..."
sqlplus -s "$DBA" @apex_rest_config_core.sql oracle oracle || \
  echo "[apex] apex_rest_config reported errors (RESTful Services only) - continuing."

echo "[apex] post-config: unlock public user, CDN images, internal ADMIN..."
sqlplus -s "$DBA" @/scripts/apex_postconfig.sql

echo "[apex] APEX install complete."
