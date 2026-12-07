#!/usr/bin/env bash
# Richtet die EC2-Instanz aws-01 (AWS Learner Lab, Ubuntu) als Kubernetes-Zielsystem ein:
# k3s als Ein-Node-Cluster (enthaelt containerd, Traefik als Ingress auf Port 80, local-path-Volumes).
# Als Benutzer ubuntu auf der Instanz ausfuehren:
#
#   curl -fsSL https://raw.githubusercontent.com/m324-ap23a-team3/infra/main/vm/aws-01/setup.sh | bash
#
# Danach den oeffentlichen Deploy-Key des Workflows in ~/.ssh/authorized_keys eintragen (docs/aws-01.md)
# und den Workflow «Deploy aws-01» starten. Mehrfach ausfuehrbar.
set -euo pipefail

K3S_VERSION=${K3S_VERSION:-v1.37.3+k3s1}

if command -v k3s >/dev/null 2>&1 && k3s --version | grep -q "${K3S_VERSION%%+*}"; then
  echo "k3s ${K3S_VERSION} ist bereits installiert."
else
  # Offizielles Installationsskript, Version fest. Kubeconfig lesbar fuer ubuntu (kubectl ohne sudo).
  curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="$K3S_VERSION" \
    INSTALL_K3S_EXEC="server --write-kubeconfig-mode 644" sh -
fi

echo "Warte auf den Node ..."
for _ in $(seq 60); do
  if kubectl get nodes 2>/dev/null | grep -q ' Ready'; then
    kubectl get nodes -o wide
    exit 0
  fi
  sleep 5
done
echo "Node nicht bereit. Log pruefen: sudo journalctl -u k3s" >&2
exit 1
