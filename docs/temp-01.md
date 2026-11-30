# temp-01: VM mit GitHub-Runner und Deployment

Testumgebung für [infra#4](https://github.com/m324-ap23a-team3/infra/issues/4) (Deployment Variante 1: Docker Compose auf einer VM).

| Punkt | Wert |
|---|---|
| Host | Proxmox-Node `opten-pm01`, VM-ID `9001`, Name `temp-01` |
| System | Alpine Linux 3.24 (Cloud-Image, ~150 MB), nur Docker, Gast-Agent und 2 GB Swap |
| Ressourcen | 1 GB RAM, 2 vCPU, 16 GB Disk, DHCP auf `vmbr0` |
| Runner | Container `github-runner` ([myoung34/github-runner](https://github.com/myoung34/docker-github-actions-runner)), Repo-Runner von `infra`, Label `temp-01` |
| Dienste | MS1 auf Port `8081`, MS2 auf Port `8082`, je eine MariaDB (nur intern) |

## Ablauf

```mermaid
flowchart LR
    P[Push auf main in infra<br/>oder manueller Start] --> R[Runner temp-01]
    R --> C[checkout infra, ms1, ms2]
    C --> B[docker build<br/>ms1:SHA, ms2:SHA]
    B --> U[docker compose up --wait]
    U --> S[Smoke Test /health]
```

- Workflow: [`.github/workflows/deploy-temp-01.yml`](../.github/workflows/deploy-temp-01.yml)
- Compose: [`deploy/temp-01/compose.yml`](../deploy/temp-01/compose.yml)
- Die Images baut der Runner auf der VM selbst. Der Tag ist der Commit-SHA von ms1 bzw. ms2, alte Tags werden nach dem Deploy gelöscht.
- Andere Stände deployen: Actions → «Deploy temp-01» → «Run workflow», dort `ms1_ref` und `ms2_ref` setzen.
- Kein `pull_request`-Trigger: Das Repo ist public, Code aus Forks darf nie auf dem Self-hosted Runner laufen.

## Secrets

Environment `temp-01` im Repo `infra` (Settings → Environments), nichts davon steht im Repo:

| Secret | Zweck |
|---|---|
| `MS1_DB_PASSWORT`, `MS1_DB_ROOT_PASSWORT` | MariaDB von MS1 |
| `MS2_DB_PASSWORT`, `MS2_DB_ROOT_PASSWORT` | MariaDB von MS2 |

Die Passwörter gelten ab dem ersten Start der DB. Später ändern heisst: Volume löschen (`docker volume rm temp-01_ms1-db-daten`) oder Passwort in MariaDB selbst ändern.

## VM neu aufsetzen

Alles Nötige steckt in [`vm/temp-01/`](../vm/temp-01/): `create-vm.sh` lädt das Alpine-Image (SHA-512 geprüft), legt `user-data.yaml` als Cloud-init-Snippet ab, erstellt die VM und wartet auf ihre IP. Cloud-init installiert Docker und startet den Runner.

1. Registrierungs-Token holen (Repo-Admin, 1 h gültig):

   ```bash
   gh api -X POST repos/m324-ap23a-team3/infra/actions/runners/registration-token --jq .token
   ```

2. Alten Runner entfernen, falls vorhanden: Settings → Actions → Runners → `temp-01` → Remove.
3. Auf dem Proxmox-Node als root (Weboberfläche → Node → Shell):

   ```bash
   qm stop 9001; qm destroy 9001 --purge            # nur wenn die VM schon existiert
   export RUNNER_TOKEN=<Token aus Schritt 1>
   export SSH_PUBKEY="ssh-ed25519 AAAA... name"      # optional, Login als Benutzer alpine
   curl -fsSL https://raw.githubusercontent.com/m324-ap23a-team3/infra/main/vm/temp-01/create-vm.sh | bash
   ```

4. Nach 3–5 Minuten ist der Runner unter Settings → Actions → Runners online. Dann «Deploy temp-01» starten.

Werte wie VM-ID, RAM oder Storage lassen sich per Umgebungsvariable übersteuern (`VMID`, `MEMORY`, `CORES`, `DISK_SIZE`, `STORAGE`, `BRIDGE`), siehe Kopf von `create-vm.sh`.

## Betrieb

| Aufgabe | Befehl (auf der VM, `doas` vor Docker-Befehlen) |
|---|---|
| Status | `docker ps` |
| Logs eines Dienstes | `docker logs temp-01-ms1-1` |
| Runner-Log | `docker logs github-runner` |
| Speicher | `free -m`, `df -h /` |

Zugang: `ssh alpine@<IP>` mit dem Schlüssel aus `SSH_PUBKEY`, sonst über die serielle Konsole in Proxmox (`qm terminal 9001`).
