#!/usr/bin/env bash
# Sudoku Heist auf raspi5 aktualisieren (User cursor darf docker). Daten liegen im Volume sudokuheist_data.
set -euo pipefail
# Nur committeten Stand deployen, sonst geht halbfertiger Code einer parallelen Claude-Session mit (Notfall: DEPLOY_DIRTY=1 ./…)
[ -n "${DEPLOY_DIRTY:-}" ] || [ -z "$(git -C "$(dirname "$0")" status --porcelain)" ] || { git -C "$(dirname "$0")" status --short; echo "❌ Nicht committete Änderungen – erst committen (oder DEPLOY_DIRTY=1)"; exit 1; }
cd "$(dirname "$0")"
SSH="ssh -i $HOME/.ssh/cursor_raspi_ed25519"
ZIEL="${ZIEL:-cursor@$(getent hosts raspi5 >/dev/null && echo raspi5 || echo raspi5.local)}"  # raspi5 löst nicht auf → raspi5.local; von Hand: ZIEL=… ./deploy.sh
rsync -a --delete -e "$SSH" --exclude .git --exclude .venv --exclude data --exclude __pycache__ \
  --exclude tests --exclude .pytest_cache --exclude '*.db' --exclude .env ./ $ZIEL:sudokuheist/
$SSH $ZIEL 'set -e
cd ~/sudokuheist
# Volume gehört seit der Umstellung dem App-User (früher lief der Container als root)
docker run --rm -v sudokuheist_sudokuheist_data:/data alpine:3.22 chown -R 10005 /data
docker compose up -d --build --remove-orphans
sleep 4
docker exec sudokuheist python -c "import urllib.request; print(urllib.request.urlopen(\"http://127.0.0.1:8000/sudokuheist/health\").read().decode())" && echo " <- sudokuheist läuft"'
# Deploy-Stempel ins Journal → Loki → Markierung in Grafana „Logs“ (Roman_XRay, ADR-019)
$SSH $ZIEL "logger -t deploy 'app=sudokuheist commit=$(git rev-parse --short HEAD)'"
