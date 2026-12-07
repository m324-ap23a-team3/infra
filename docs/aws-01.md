# aws-01: Kubernetes (k3s) auf EC2 im AWS Learner Lab

Zielsystem für [infra#3](https://github.com/m324-ap23a-team3/infra/issues/3) und zweite Deployment-Variante für [infra#5](https://github.com/m324-ap23a-team3/infra/issues/5): dieselben Releases wie [temp-01](temp-01.md), aber auf Kubernetes statt Docker Compose.

| Punkt | Wert |
|---|---|
| Konto | AWS Academy Learner Lab, Region `us-east-1` |
| Instanz | EC2 `t3.medium` (2 vCPU, 4 GB RAM), 20 GB gp3, Ubuntu 26.04 LTS |
| Adresse | Repo-Variable `AWS01_HOST` (öffentliche IPv4 der Instanz) |
| Cluster | [k3s](https://k3s.io) `v1.37.3+k3s1`, ein Node, Namespace `m324` |
| Dienste | Traefik-Ingress auf Port `80`: `/ms1/...` → MS1, `/ms2/...` → MS2 (gleiche Pfade wie temp-01). Je eine MariaDB als StatefulSet, nur im Cluster |
| Deploy | Workflow [Deploy aws-01](../.github/workflows/deploy-aws-01.yml) auf einem GitHub-Runner, Zugriff per SSH |

## Ablauf

```mermaid
flowchart LR
    T[Release ms1/ms2<br/>service.yml] -->|repository_dispatch| P[release-pr.yml<br/>Tag in temp-01 und aws-01]
    P -->|Merge| D1[deploy-temp-01.yml<br/>Docker Compose]
    P -->|Merge| D2[deploy-aws-01.yml<br/>kubectl apply per SSH]
    D2 --> R[Rollout abwarten]
    R --> S[Smoke Test /health]
```

| Datei | Aufgabe |
|---|---|
| [`deploy/aws-01/`](../deploy/aws-01/) | Kustomize: Namespace, MariaDB-StatefulSets mit Volume, Deployments und Services für MS1/MS2, Ingress |
| [`.github/workflows/deploy-aws-01.yml`](../.github/workflows/deploy-aws-01.yml) | Bei Push auf `main` (Änderung in `deploy/aws-01`) oder von Hand: Manifeste und DB-Secrets anwenden, Rollout abwarten, Smoke Test, Log-Auszug von MS1 und MS2 in der Zusammenfassung des Laufs |
| [`.github/workflows/release-pr.yml`](../.github/workflows/release-pr.yml) | Setzt den neuen Tag in beiden Umgebungen |
| [`vm/aws-01/setup.sh`](../vm/aws-01/setup.sh) | Installiert k3s auf der Instanz |

- **Rollout:** Rolling Update mit `maxUnavailable: 0`. Der neue Pod muss `/health` bestehen, bevor der alte stoppt.
- **Probes:** Readiness auf `/health` (prüft auch die Datenbank), Liveness auf `/health/live` (nur der Prozess). Fällt die DB aus, nimmt Kubernetes den Pod aus dem Verkehr, startet ihn aber nicht neu.
- **Rollback:** Workflow «Release-PR» von Hand mit der früheren Version starten oder den Release-PR reverten (deployt den alten Tag), im Notfall sofort auf der Instanz: `kubectl -n m324 rollout undo deployment/ms1`. Runbook: [rollback.md](rollback.md).
- **MS2 → MS1:** `Ms1__BasisUrl=http://ms1:8080` (Service-Name im Cluster).
- Die Pakete auf ghcr.io sind public, k3s zieht ohne Login.

## Zugriff und Secrets

Nichts davon steht im Repo.

| Name | Art | Zweck |
|---|---|---|
| `AWS01_HOST` | Repo-Variable | IPv4 der Instanz. Ändert sich bei jedem Neustart des Labs, wenn keine Elastic IP zugewiesen ist |
| `AWS01_SSH_KEY` | Repo-Secret | Privater Deploy-Key (ed25519), nur für den Workflow. Der öffentliche Teil steht in `~/.ssh/authorized_keys` der Instanz (Kommentar `github-actions-deploy-aws-01`) |
| `AWS01_KNOWN_HOSTS` | Repo-Secret | Host-Key der Instanz (`ssh-keyscan`), damit der Workflow nur mit dieser Instanz spricht |
| `AWS01_MS1_DB_PASSWORT`, `AWS01_MS1_DB_ROOT_PASSWORT` | Repo-Secret | MariaDB von MS1, im Cluster als Secret `ms1-db` |
| `AWS01_MS2_DB_PASSWORT`, `AWS01_MS2_DB_ROOT_PASSWORT` | Repo-Secret | MariaDB von MS2, im Cluster als Secret `ms2-db` |

Repo-Secrets statt Environment, weil nur Admins ein Environment `aws-01` anlegen können. Sobald es existiert, die Secrets dorthin verschieben und im Workflow `environment: aws-01` setzen.

Das Team verbindet sich mit dem eigenen Schlüssel: `ssh ubuntu@<AWS01_HOST>`, dann `kubectl -n m324 get pods`. `labsuser.pem` und die AWS-Keys aus «AWS Details» kommen nie ins Repo und in kein Secret.

### Security Group

| Port | Quelle | Zweck |
|---|---|---|
| 22/TCP | `0.0.0.0/0` | SSH. GitHub-Runner haben wechselnde IP-Adressen, Login nur mit Schlüssel |
| 80/TCP | `0.0.0.0/0` | Ingress für MS1 und MS2 |

Die API von k3s (6443) und die DB-Ports bleiben zu.

## Einrichten

1. Instanz in der AWS-Konsole erstellen (Werte siehe oben), Ports gemäss Security Group öffnen.
2. Auf der Instanz als `ubuntu`:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/m324-ap23a-team3/infra/main/vm/aws-01/setup.sh | bash
   ```

3. Deploy-Key erzeugen, öffentlichen Teil auf der Instanz eintragen, Secrets und Variable setzen:

   ```bash
   ssh-keygen -t ed25519 -N "" -C github-actions-deploy-aws-01 -f deploy-aws-01
   ssh ubuntu@<IP> 'cat >> ~/.ssh/authorized_keys' < deploy-aws-01.pub
   gh secret set AWS01_SSH_KEY -R m324-ap23a-team3/infra < deploy-aws-01
   ssh-keyscan <IP> | gh secret set AWS01_KNOWN_HOSTS -R m324-ap23a-team3/infra
   gh variable set AWS01_HOST -R m324-ap23a-team3/infra --body <IP>
   rm deploy-aws-01 deploy-aws-01.pub
   ```

4. DB-Passwörter als Secrets setzen (`gh secret set AWS01_MS1_DB_PASSWORT ...`, alle vier), danach Workflow «Deploy aws-01» starten.

## Learner Lab: Einschränkungen

- Die Instanz läuft nur, solange das Lab gestartet ist. Nach dem Start kommt k3s mit allen Pods von selbst wieder hoch.
- Ohne Elastic IP ändert sich die öffentliche IP bei jedem Neustart: `AWS01_HOST` und `AWS01_KNOWN_HOSTS` neu setzen (Schritt 3, ohne neuen Key).
- Budget: Lab stoppen, wenn niemand daran arbeitet.

## Bekannte Stolperstelle: AppArmor unter Ubuntu 26.04

Das AppArmor-Profil `cri-containerd.apparmor.d` verbietet Signale zwischen Prozessen im selben Container (`dmesg`: `apparmor="DENIED" operation="signal"`). MariaDB bleibt dann beim ersten Start hängen («Signal handler thread did not exit»), alle getesteten Versionen (11.4, 11.8, 12.3). Darum laufen nur die DB-Pods mit `appArmorProfile: Unconfined`, dafür als Benutzer `mysql` (999) statt root. MS1 und MS2 sind nicht betroffen.

## Betrieb

| Aufgabe | Befehl (auf der Instanz) |
|---|---|
| Status | `kubectl -n m324 get pods,svc,ingress` |
| Logs | `kubectl -n m324 logs deploy/ms1` |
| Neu starten | `kubectl -n m324 rollout restart deploy/ms1` |
| Rollback | `kubectl -n m324 rollout undo deploy/ms1` |
| Ressourcen | `kubectl top pods -n m324`, `free -m`, `df -h /` |
