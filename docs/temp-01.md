# temp-01: VM mit GitHub-Runner und Deployment

Testumgebung für [infra#4](https://github.com/m324-ap23a-team3/infra/issues/4) (Deployment Variante 1: Docker Compose auf einer VM).

| Punkt | Wert |
|---|---|
| Host | Proxmox-Node `opten-pm01`, VM-ID `9001`, Name `temp-01` |
| System | Alpine Linux 3.24 (Cloud-Image, ~150 MB), nur Docker, Gast-Agent und 2 GB Swap |
| Ressourcen | 1 GB RAM, 2 vCPU, 16 GB Disk, DHCP auf `vmbr0` |
| Runner | Container `github-runner` ([myoung34/github-runner](https://github.com/myoung34/docker-github-actions-runner)), Repo-Runner von `infra`, Label `temp-01` |
| Dienste | nginx auf Port `80`: `/ms1/...` → MS1, `/ms2/...` → MS2, öffentlich unter https://m324.opten.beer (Cloudflare Tunnel `opten-s03`, Repo OPTEN/opten-Proxmox). Je eine MariaDB, nur intern |

## Ablauf

```mermaid
flowchart LR
    M[Push auf main<br/>ms1 oder ms2] --> T[Template service.yml<br/>Test, Release vX.Y.Z,<br/>Image ghcr.io X.Y.Z]
    T -->|repository_dispatch| P[release-pr.yml<br/>PR in infra mit neuem Tag]
    P -->|Merge| D[deploy-temp-01.yml<br/>auf Runner temp-01]
    D --> S[Smoke Test /health]
```

| Datei | Aufgabe |
|---|---|
| [`.github/workflows/service.yml`](../.github/workflows/service.yml) | Template für ms1 und ms2: Tests bei jedem PR. Bei Push auf `main` zusätzlich Release `vX.Y.Z` (nur bei Änderung an `src/` oder `Dockerfile`), Image `ghcr.io/m324-ap23a-team3/<app>:X.Y.Z` und `:sha-<kurz>`, Dispatch an infra |
| [`.github/workflows/release-pr.yml`](../.github/workflows/release-pr.yml) | Setzt den neuen Tag in der Compose-Datei, ein PR pro App (Branch `release/<app>`, wird bei weiteren Releases aktualisiert) |
| [`.github/workflows/deploy-temp-01.yml`](../.github/workflows/deploy-temp-01.yml) | Bei Push auf `main` (Merge eines Release-PR) oder von Hand: `docker compose up`, Smoke Test, Log-Auszug von MS1 und MS2 in der Zusammenfassung des Laufs |
| [`deploy/temp-01/compose.yml`](../deploy/temp-01/compose.yml) | Fixe Image-Tags, die auf temp-01 laufen |

- Aufruf in ms1 und ms2 (`.github/workflows/ci.yml`): `uses: m324-ap23a-team3/infra/.github/workflows/service.yml@main`, Pflicht-Check im Branch-Schutz heisst dadurch `ci / test`.
- Version nach [D2](https://github.com/m324-ap23a-team3/team/blob/main/docs/Branching_Versionierung.md): Label `major` oder `minor` am PR in ms1/ms2 bestimmt die Stufe, ohne Label Patch. Git-Tag mit `v` (`v1.2.0`), Image-Tag ohne (`ms1:1.2.0`).
- Rollback: Workflow «Release-PR» von Hand mit der früheren Version starten oder den Release-PR reverten, der Merge deployt den alten Tag. Runbook: [rollback.md](rollback.md).
- Die Pakete `ms1` und `ms2` auf ghcr.io sind public, der Runner zieht ohne Login.
- Kein `pull_request`-Trigger auf dem Self-hosted Runner: Das Repo ist public, Code aus Forks darf dort nie laufen.

## Secrets

Nichts davon steht im Repo.

| Secret | Wo | Zweck |
|---|---|---|
| `INFRA_DISPATCH_TOKEN` | Org-Secret, nur für ms1 und ms2 | Fine-grained PAT, nur Repo `infra`, Recht *Contents: Read and write*. Löst `release-pr.yml` aus |
| `MS1_DB_PASSWORT`, `MS1_DB_ROOT_PASSWORT` | Environment `temp-01` in infra | MariaDB von MS1 |
| `MS2_DB_PASSWORT`, `MS2_DB_ROOT_PASSWORT` | Environment `temp-01` in infra | MariaDB von MS2 |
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
