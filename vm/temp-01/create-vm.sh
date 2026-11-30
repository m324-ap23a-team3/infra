#!/usr/bin/env bash
# Erstellt die VM temp-01 auf einem Proxmox-Node: Alpine-Cloud-Image, Docker, GitHub-Runner.
# Als root auf dem Proxmox-Node ausfuehren (z. B. in der Node-Shell der Weboberflaeche):
#
#   export RUNNER_TOKEN=<Registrierungs-Token>        # 1 h gueltig, siehe docs/temp-01.md
#   export SSH_PUBKEY="ssh-ed25519 AAAA... name"      # optional
#   curl -fsSL https://raw.githubusercontent.com/m324-ap23a-team3/infra/main/vm/temp-01/create-vm.sh | bash
#
# Alle Werte unten lassen sich per Umgebungsvariable uebersteuern.
set -euo pipefail

VMID=${VMID:-9001}
NAME=${NAME:-temp-01}
MEMORY=${MEMORY:-1024}
CORES=${CORES:-2}
DISK_SIZE=${DISK_SIZE:-16G}
BRIDGE=${BRIDGE:-vmbr0}
STORAGE=${STORAGE:-local-lvm}
SNIPPET_STORAGE=${SNIPPET_STORAGE:-local}
REPO=${REPO:-m324-ap23a-team3/infra}
REF=${REF:-main}
ALPINE_RELEASE=${ALPINE_RELEASE:-3.24.4}
ALPINE_IMAGE=alpine-${ALPINE_RELEASE}-x86_64-cloudinit-r0.qcow2
ALPINE_URL=https://dl-cdn.alpinelinux.org/alpine/v${ALPINE_RELEASE%.*}/releases/cloud/${ALPINE_IMAGE}
SSH_PUBKEY=${SSH_PUBKEY:-}
: "${RUNNER_TOKEN:?RUNNER_TOKEN fehlt: gh api -X POST repos/${REPO}/actions/runners/registration-token --jq .token}"

if qm status "$VMID" >/dev/null 2>&1; then
  echo "VM $VMID existiert bereits. Neu aufsetzen: qm stop $VMID && qm destroy $VMID --purge" >&2
  exit 1
fi

# 1. Alpine-Cloud-Image holen und pruefen (wird zwischengespeichert)
cache=/var/lib/vz/template/cache
img=$cache/$ALPINE_IMAGE
mkdir -p "$cache"
if [ ! -f "$img" ]; then
  echo "Lade $ALPINE_URL"
  curl -fL --retry 3 -o "$img.part" "$ALPINE_URL"
  echo "$(curl -fsSL "$ALPINE_URL.sha512" | cut -d' ' -f1)  $img.part" | sha512sum -c -
  mv "$img.part" "$img"
fi

# 2. Cloud-init-Snippet schreiben (aus dem Checkout neben dem Skript oder von GitHub)
script_dir=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)
if [ -n "$script_dir" ] && [ -f "$script_dir/user-data.yaml" ]; then
  user_data=$(cat "$script_dir/user-data.yaml")
else
  user_data=$(curl -fsSL "https://raw.githubusercontent.com/${REPO}/${REF}/vm/temp-01/user-data.yaml")
fi
if [ -n "$SSH_PUBKEY" ]; then ssh_keys="[\"$SSH_PUBKEY\"]"; else ssh_keys="[]"; fi
user_data=${user_data//__RUNNER_TOKEN__/$RUNNER_TOKEN}
user_data=${user_data//__SSH_KEYS__/$ssh_keys}

snippet=$NAME-user-data.yaml
snippet_path=$(pvesm path "$SNIPPET_STORAGE:snippets/$snippet")
mkdir -p "$(dirname "$snippet_path")"
( umask 077; printf '%s\n' "$user_data" > "$snippet_path" )

# 3. VM anlegen und starten
qm create "$VMID" \
  --name "$NAME" \
  --description "M324 Team 3: GitHub-Runner und Deployment ms1/ms2. Erstellt mit ${REPO}/vm/temp-01/create-vm.sh" \
  --tags "m324;github-runner" \
  --ostype l26 --cpu host --cores "$CORES" --memory "$MEMORY" \
  --net0 "virtio,bridge=$BRIDGE" \
  --scsihw virtio-scsi-single \
  --scsi0 "$STORAGE:0,import-from=$img,discard=on,ssd=1" \
  --ide2 "$STORAGE:cloudinit" \
  --boot order=scsi0 \
  --serial0 socket --vga serial0 \
  --agent enabled=1 \
  --ipconfig0 ip=dhcp \
  --cicustom "user=$SNIPPET_STORAGE:snippets/$snippet" \
  --onboot 1
qm disk resize "$VMID" scsi0 "$DISK_SIZE"
qm start "$VMID"

# 4. Auf die IP warten (Gast-Agent wird von cloud-init installiert)
echo "VM $VMID gestartet, warte auf IP (cloud-init installiert Docker, dauert ein paar Minuten) ..."
for _ in $(seq 60); do
  ip=$(qm guest cmd "$VMID" network-get-interfaces 2>/dev/null | perl -MJSON -0777 -ne '
    for my $i (@{decode_json($_)}) { next unless $i->{name} eq "eth0";
      for my $a (@{$i->{"ip-addresses"} || []}) { print "$a->{q(ip-address)}\n" if $a->{q(ip-address-type)} eq "ipv4" } }' \
    2>/dev/null | head -n1 || true)
  if [ -n "$ip" ]; then echo "temp-01 laeuft: $ip"; exit 0; fi
  sleep 10
done
echo "Keine IP vom Gast-Agent erhalten. Konsole pruefen: qm terminal $VMID" >&2
