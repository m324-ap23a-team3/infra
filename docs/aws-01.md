# aws-01: Zielsystem im AWS Learner Lab

Zielsystem für [infra#3](https://github.com/m324-ap23a-team3/infra/issues/3) (AWS-Zugang und Zielsystem einrichten). Aufbau wie [temp-01](temp-01.md): Die Pipeline erreicht die Instanz über einen Self-hosted Runner, der auf der Instanz selbst läuft. Das Deployment folgt in [infra#5](https://github.com/m324-ap23a-team3/infra/issues/5) (Variante 2).

| Punkt | Wert |
|---|---|
| Konto | AWS Academy Learner Lab (Konto von Gabriel) |
| Region | `us-east-1` (N. Virginia) |
| Instanz | EC2 `m324-target`, `t3.medium` (2 vCPU, 4 GB RAM), 20–30 GB gp3 |
| System | Ubuntu Server 24.04 LTS, Docker und Compose-Plugin aus den Ubuntu-Paketquellen |
| Adresse | Elastic IP, bleibt über Neustarts des Labs gleich (Wert steht in der AWS-Konsole, nicht im Repo) |
| Runner | Container `github-runner` ([myoung34/github-runner](https://github.com/myoung34/docker-github-actions-runner)), Repo-Runner von `infra`, Label `aws-01` |
| Nachweis | Workflow [Check aws-01](../.github/workflows/check-aws-01.yml) |

## Zugriff

| Wer | Wie | Zugangsdaten |
|---|---|---|
| Pipeline | Self-hosted Runner `aws-01`, Job mit `runs-on: [self-hosted, aws-01]` | Keine im Repo. Der Runner baut die Verbindung zu GitHub selbst auf, die Registrierung liegt auf der Instanz |
| Team | `ssh ubuntu@<Elastic IP>` mit dem eigenen Schlüssel | Öffentliche Schlüssel in `~/.ssh/authorized_keys` der Instanz |
| AWS-Konsole | Nur über das Learner Lab (Gabriel) | Learner-Lab-Login, nicht teilbar |

Für die Pipeline braucht es weder AWS-Keys noch einen SSH-Schlüssel in GitHub. Das passt zum Learner Lab: Dessen AWS-Keys sind temporär und laufen mit jeder Session ab.

### Security Group `m324-target-sg`

| Port | Quelle | Zweck |
|---|---|---|
| 22/TCP | IP-Adressen des Teams (oder `0.0.0.0/0`, nur Schlüssel-Login) | SSH für das Team |
| 8081, 8082/TCP | `0.0.0.0/0` | MS1 und MS2, sobald deployt (gleiche Ports wie temp-01) |

Für den Runner braucht es keine eingehende Regel, er verbindet sich nur ausgehend zu GitHub. Die DB-Ports bleiben zu.

## Secrets

Nichts davon steht im Repo.

| Secret | Wo | Zweck |
|---|---|---|
| Runner-Registrierungs-Token | Nur beim Einrichten, als Umgebungsvariable auf der Instanz | 1 h gültig, danach wertlos |
| `MS1_DB_PASSWORT`, `MS1_DB_ROOT_PASSWORT`, `MS2_DB_PASSWORT`, `MS2_DB_ROOT_PASSWORT` | Environment `aws-01` in infra (für das Deployment in infra#5) | MariaDB von MS1 und MS2 |

`labsuser.pem` (Schlüssel `vockey` aus dem Learner Lab) und die AWS-Keys aus «AWS Details» kommen nie ins Repo und in kein Secret.

## Einrichten

1. Instanz in der AWS-Konsole erstellen (Werte siehe oben), Elastic IP zuweisen.
2. Registrierungs-Token holen (Repo-Admin, 1 h gültig):

   ```bash
   gh api -X POST repos/m324-ap23a-team3/infra/actions/runners/registration-token --jq .token
   ```

3. Auf der Instanz als `ubuntu`:

   ```bash
   export RUNNER_TOKEN=<Token aus Schritt 2>
   curl -fsSL https://raw.githubusercontent.com/m324-ap23a-team3/infra/main/vm/aws-01/setup.sh | bash
   ```

   Vor dem Merge statt `main` den Branch `feature/3-aws-01` in der URL verwenden.
4. Runner unter Settings → Actions → Runners prüfen (`aws-01`, Idle).
5. Workflow «Check aws-01» starten (Actions → Check aws-01 → Run workflow). Das geht erst, wenn die Datei auf `main` liegt.

Runner neu registrieren: alten Runner unter Settings → Actions → Runners entfernen, neues Token holen, Skript mit `RUNNER_NEU=1` erneut ausführen.

## Learner Lab: Einschränkungen

- Die Instanz läuft nur, solange das Lab gestartet ist. Ist das Lab aus, ist der Runner offline und Jobs mit `aws-01` warten.
- Nach dem Start des Labs starten Docker und der Runner-Container von selbst (`--restart unless-stopped`).
- GitHub entfernt Self-hosted Runner, die 14 Tage offline waren. Danach neu registrieren (siehe oben).
- Budget: Lab stoppen, wenn niemand daran arbeitet. Die Elastic IP kostet auch bei gestoppter Instanz ein paar Rappen pro Tag.
- Meldet «Check aws-01» keine EC2-Metadaten, ist das Hop-Limit von IMDSv2 auf 1. Für den Nachweis reicht dann die Docker-Ausgabe, oder in der Konsole: Instanz → Actions → Instance settings → Modify instance metadata options → Hop limit 2.

## Betrieb

| Aufgabe | Befehl (auf der Instanz) |
|---|---|
| Status | `docker ps` |
| Runner-Log | `docker logs github-runner` |
| Speicher | `free -m`, `df -h /` |
