# infra – Deployment

Teil von **M324 Projekt 4: Ticketsystem**. Team-Repo: [m324-ap23a-team3/team](https://github.com/m324-ap23a-team3/team)

Rechte: Team `devops` (alle Mitglieder, Maintain). `main` ist geschützt, Änderungen nur über Pull Request mit 1 Approval.

Wo die Deployment-Konfiguration für das Gesamtsystem endgültig liegt (hier oder in `ms1`/`ms2`), entscheiden wir in [P4 Continuous Deployment](https://gitlab.com/ch-tbz-it/Stud/m324/-/blob/nuy/Projekt/P4_Praxis_CD.md).

Images aus den Build-Pipelines:

- `ghcr.io/m324-ap23a-team3/ms1:<commit-sha>`
- `ghcr.io/m324-ap23a-team3/ms2:<commit-sha>`

## Umgebungen

| Umgebung | Inhalt | Doku |
|---|---|---|
| `temp-01` | Alpine-VM auf Proxmox mit Self-hosted Runner, baut ms1/ms2 und startet sie mit Docker Compose | [docs/temp-01.md](docs/temp-01.md) |

| Ordner | Inhalt |
|---|---|
| [`vm/temp-01/`](vm/temp-01/) | VM erstellen: `create-vm.sh` (Proxmox-Node) und Cloud-init `user-data.yaml` |
| [`deploy/temp-01/`](deploy/temp-01/) | Docker Compose für MS1, MS2 und die DBs |
| [`.github/workflows/`](.github/workflows/) | `deploy-temp-01.yml`: Build und Deploy auf dem Runner `temp-01` |
