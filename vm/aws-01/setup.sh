#!/usr/bin/env bash
# Richtet die EC2-Instanz aws-01 (AWS Learner Lab, Ubuntu 24.04) als Zielsystem ein:
# Docker mit Compose-Plugin und den GitHub-Runner als Container (Label aws-01).
# Als Benutzer ubuntu auf der Instanz ausfuehren:
#
#   export RUNNER_TOKEN=<Registrierungs-Token>        # 1 h gueltig, siehe docs/aws-01.md
#   curl -fsSL https://raw.githubusercontent.com/m324-ap23a-team3/infra/main/vm/aws-01/setup.sh | bash
#
# Mehrfach ausfuehrbar: Docker wird nur installiert, wenn es fehlt. Ein laufender Runner bleibt,
# solange RUNNER_NEU nicht gesetzt ist (RUNNER_NEU=1 ersetzt den Container).
set -euo pipefail

REPO=${REPO:-m324-ap23a-team3/infra}
RUNNER_NAME=${RUNNER_NAME:-aws-01}
LABELS=${LABELS:-aws-01}
RUNNER_IMAGE=${RUNNER_IMAGE:-myoung34/github-runner:2.338.2-ubuntu-noble}
RUNNER_NEU=${RUNNER_NEU:-}

# 1. Docker und Compose-Plugin aus den Ubuntu-Paketquellen
if ! command -v docker >/dev/null 2>&1; then
  sudo apt-get update
  sudo apt-get install -y docker.io docker-compose-v2
fi

# Logs der Container begrenzen, damit die Disk nicht vollläuft
if [ ! -f /etc/docker/daemon.json ]; then
  sudo tee /etc/docker/daemon.json >/dev/null <<'EOF'
{
  "log-driver": "json-file",
  "log-opts": { "max-size": "10m", "max-file": "3" }
}
EOF
  sudo systemctl restart docker
fi
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"

# 2. GitHub-Runner als Container. Er nutzt den Docker-Daemon der Instanz ueber den Socket.
# Die Registrierung bleibt im Volume github-runner-data und ueberlebt Neustarts des Learner Labs.
if sudo docker inspect github-runner >/dev/null 2>&1; then
  if [ -z "$RUNNER_NEU" ]; then
    echo "Runner-Container existiert bereits. Ersetzen: RUNNER_NEU=1 und neues RUNNER_TOKEN setzen."
    sudo docker ps --filter name=github-runner
    exit 0
  fi
  sudo docker rm -f github-runner
  sudo docker volume rm github-runner-data >/dev/null 2>&1 || true
fi

: "${RUNNER_TOKEN:?RUNNER_TOKEN fehlt: gh api -X POST repos/${REPO}/actions/runners/registration-token --jq .token}"

sudo install -d -m 755 /opt/runner-work
( umask 077; sudo tee /etc/github-runner.env >/dev/null <<EOF
REPO_URL=https://github.com/${REPO}
RUNNER_SCOPE=repo
RUNNER_TOKEN=${RUNNER_TOKEN}
RUNNER_NAME=${RUNNER_NAME}
LABELS=${LABELS}
RUNNER_WORKDIR=/opt/runner-work
CONFIGURED_ACTIONS_RUNNER_FILES_DIR=/runner/data
DISABLE_AUTOMATIC_DEREGISTRATION=true
EOF
)
sudo chmod 600 /etc/github-runner.env

sudo docker run -d --name github-runner --restart unless-stopped \
  --env-file /etc/github-runner.env \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v github-runner-data:/runner/data \
  -v /opt/runner-work:/opt/runner-work \
  "$RUNNER_IMAGE"

# Das Token ist nur 1 h gueltig und wird nach der Registrierung nicht mehr gebraucht
# (die Registrierung liegt im Volume github-runner-data).
echo "Warte auf die Registrierung des Runners ..."
for _ in $(seq 30); do
  if sudo docker logs github-runner 2>&1 | grep -q 'Listening for Jobs'; then
    echo "Runner ${RUNNER_NAME} ist online. Pruefen: Workflow «Check aws-01» starten."
    exit 0
  fi
  sleep 5
done
echo "Runner nicht online. Log pruefen: sudo docker logs github-runner" >&2
exit 1
