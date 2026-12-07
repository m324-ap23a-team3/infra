# infra – Deployment

Teil von **M324 Projekt 4: Ticketsystem**. Team-Repo: [m324-ap23a-team3/team](https://github.com/m324-ap23a-team3/team)

Rechte: Team `devops` (alle Mitglieder, Maintain). `main` ist geschützt, Änderungen nur über Pull Request mit 1 Approval.

Wo die Deployment-Konfiguration für das Gesamtsystem endgültig liegt (hier oder in `ms1`/`ms2`), entscheiden wir in [P4 Continuous Deployment](https://gitlab.com/ch-tbz-it/Stud/m324/-/blob/nuy/Projekt/P4_Praxis_CD.md).

Images aus den Release-Pipelines (Template [`service.yml`](.github/workflows/service.yml)):

- `ghcr.io/m324-ap23a-team3/ms1:X.Y.Z` (Release `vX.Y.Z`) und `:sha-<kurz>`
- `ghcr.io/m324-ap23a-team3/ms2:X.Y.Z` (Release `vX.Y.Z`) und `:sha-<kurz>`

## Umgebungen

| Umgebung | Inhalt | Doku |
|---|---|---|
| `temp-01` | Alpine-VM auf Proxmox mit Self-hosted Runner, startet die Releases von ms1/ms2 mit Docker Compose | [docs/temp-01.md](docs/temp-01.md) |
| `aws-01` | k3s (Kubernetes, ein Node) auf EC2 im AWS Learner Lab, startet dieselben Releases per `kubectl apply` | [docs/aws-01.md](docs/aws-01.md) |

Zurück auf eine frühere Version: [docs/rollback.md](docs/rollback.md).

| Ordner | Inhalt |
|---|---|
| [`vm/temp-01/`](vm/temp-01/) | VM erstellen: `create-vm.sh` (Proxmox-Node) und Cloud-init `user-data.yaml` |
| [`vm/aws-01/`](vm/aws-01/) | EC2-Instanz einrichten: `setup.sh` (k3s) |
| [`deploy/aws-01/`](deploy/aws-01/) | Kubernetes-Manifeste (Kustomize) für MS1, MS2, die DBs und den Ingress |
| [`deploy/temp-01/`](deploy/temp-01/) | Docker Compose für MS1, MS2 und die DBs |
| [`.github/workflows/`](.github/workflows/) | `service.yml` (Template für ms1/ms2), `release-pr.yml` (PR bei neuem Release), `deploy-temp-01.yml` (Deploy auf dem Runner `temp-01`), `deploy-aws-01.yml` (Deploy auf k3s `aws-01` per SSH), `branch-aufraeumen.yml` (löscht gemergte Branches) |
