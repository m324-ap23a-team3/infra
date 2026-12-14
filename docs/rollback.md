# Rollback: zurück auf eine frühere Version

Runbook für [infra#8](https://github.com/m324-ap23a-team3/infra/issues/8). Gilt für beide Umgebungen, [temp-01](temp-01.md) und [aws-01](aws-01.md).

## Strategie

Wir rollen zurück, indem wir **eine frühere, bereits gebaute Version erneut deployen**. Es wird nichts neu gebaut und kein Tag verschoben: Jedes Release-Image bleibt unverändert in `ghcr.io` ([D2](https://github.com/m324-ap23a-team3/team/blob/main/docs/Branching_Versionierung.md)).

Welche Version läuft, steht im Repo: der Image-Tag in `deploy/temp-01/compose.yml` und `deploy/aws-01/<app>.yaml`. Ein Rollback ist deshalb ein Pull Request, der diesen Tag zurücksetzt. Der Merge deployt, genau wie bei einem Release.

| Weg | Wann | Dauer |
|---|---|---|
| **A: Workflow «Release-PR» von Hand** | Normalfall, für beide Umgebungen | rund 3 Minuten plus Review |
| B: Release-PR reverten | wenn nur der letzte Release zurück soll | gleich |
| C: `kubectl rollout undo` auf aws-01 | Notfall, wenn kein Review abgewartet werden kann | Sekunden, nur aws-01 |

## Automatisch: Smoke Test bricht das Deployment ab

Nach jedem Deployment läuft [`deploy/smoke-test.sh`](../deploy/smoke-test.sh) ([infra#6](https://github.com/m324-ap23a-team3/infra/issues/6)). Die Prüfungen stammen aus den Abnahmekriterien:

| Prüfung | Abnahmekriterium | Erwartet |
|---|---|---|
| `GET /ms1/health`, `GET /ms2/health` | Dienste und DB erreichbar | `200`, `"ok"` |
| `POST /ms1/api/mitarbeiter` gültig | US1 (ms1#4) | `201` mit ID |
| `POST /ms1/api/mitarbeiter` mit Skilllevel 6 | US1 | `400` mit Meldung bei `skilllevel` |
| `GET /ms1/api/mitarbeiter` | US2 (ms1#6) | `200`, Liste enthält den neuen Mitarbeiter |
| `POST /ms2/api/tickets` mit diesem Mitarbeiter | US3 (ms2#4), echter Aufruf MS2 → MS1 | `201` mit `mitarbeiterId` |
| `POST /ms2/api/tickets` mit unbekanntem Mitarbeiter | US3 | `400` mit Meldung bei `mitarbeiterId` |
| `POST /ms2/api/tickets` mit unbekanntem Status | US3 | `400` mit Meldung bei `status` |

Schlägt eine Prüfung (oder auf aws-01 schon der Rollout) fehl, setzt der Schritt «Rollback» die Umgebung auf den Stand vor dem Deployment zurück und prüft ihn erneut. Der Lauf bleibt rot.

| Umgebung | Was zurückgesetzt wird |
|---|---|
| temp-01 | Die Images, die vor dem Deployment liefen (Compose-Override mit den alten Tags) |
| aws-01 | Nur die Deployments, deren Revision sich geändert hat (`kubectl rollout undo --to-revision`) |

Danach stimmt die Umgebung nicht mehr mit dem Repo überein: Fehler beheben oder den Tag mit Weg A zurücksetzen, sonst deployt der nächste Lauf wieder die fehlerhafte Version. Beim ersten Deployment gibt es keinen Stand von vorher, dann nur eine Warnung.

Jeder Lauf legt einen Mitarbeiter «Deploy Smoke Test» und ein Ticket «Smoke Test» an. Lokal oder gegen eine Umgebung: `./deploy/smoke-test.sh https://m324.opten.beer`.

## Weg A: Workflow «Release-PR» von Hand

1. Version wählen: Releases von [ms1](https://github.com/m324-ap23a-team3/ms1/releases) oder [ms2](https://github.com/m324-ap23a-team3/ms2/releases). Einschränkungen unten beachten.
2. infra → Actions → **Release-PR** → **Run workflow**: `app` (ms1 oder ms2) und `version` ohne `v`, z. B. `1.2.0`. Oder:

   ```bash
   gh workflow run release-pr.yml -R m324-ap23a-team3/infra -f app=ms2 -f version=1.2.0
   ```

3. Der Workflow öffnet den Pull Request «ms2 1.2.0 auf temp-01 und aws-01». Review und Merge.
4. Der Merge startet «Deploy temp-01» und «Deploy aws-01». Prüfen wie unter «Kontrolle».

## Weg B: Release-PR reverten

Im gemergten Release-PR auf **Revert** klicken, den entstandenen Pull Request reviewen und mergen. Funktioniert nur sauber für den **letzten** Release einer App. Liegt schon ein neuerer darüber, gibt es einen Konflikt: dann Weg A.

## Weg C: Notfall auf aws-01

```bash
ssh ubuntu@<AWS01_HOST>
kubectl -n m324 rollout undo deployment/ms2       # zurück auf die vorherige Version
kubectl -n m324 rollout status deployment/ms2
```

Danach stimmt der Cluster nicht mehr mit dem Repo überein. **Sofort Weg A nachholen**, sonst deployt der nächste Merge wieder die fehlerhafte Version. Für temp-01 gibt es keinen solchen Weg, dort läuft alles über den Pull Request.

## Kontrolle

| Prüfung | Wo |
|---|---|
| Beide Deploy-Läufe grün, Smoke Test bestanden | infra → Actions |
| Log-Auszug zeigt den Start der Dienste | Zusammenfassung des Laufs |
| `/health` meldet `"datenbank": "ok"` | `https://m324.opten.beer/ms1/health`, `…/ms2/health` |
| Richtige Version läuft | Tag in `deploy/temp-01/compose.yml` auf `main`; auf aws-01 `kubectl -n m324 get deploy -o wide` |

## Einschränkungen

- **Datenbank:** Migrationen laufen nur vorwärts. Nach einem Rollback arbeitet die alte Version mit dem neueren Schema. Das geht gut, solange die Migration nur etwas hinzugefügt hat. Hat sie etwas umbenannt oder entfernt, hilft kein Rollback: dann mit einem Fix vorwärts gehen oder die DB aus einem Backup zurückholen. Stand heute hat jeder Service genau eine Migration.
- **Probes auf aws-01:** Die Liveness-Probe ruft `/health/live` auf. Den Endpunkt gibt es erst ab **ms1 1.1.0** und **ms2 1.2.0**. Ältere Versionen würden dort dauernd neu gestartet. Wer weiter zurück muss, setzt im selben Pull Request die Probe wieder auf `/health`.
- **Alte Tags mit `v`:** Die Images bis `ms1:v1.0.0` und `ms2:v1.0.3` haben ein `v` im Tag. Der Workflow nimmt nur `X.Y.Z` an, für diese Versionen den Tag von Hand im Pull Request setzen.
- **Neuer Release während des Rollbacks:** Ein Merge in ms1/ms2 erzeugt einen neuen Release-PR. Nicht mergen, bevor der Fehler behoben ist.
- **Review nötig:** `main` ist geschützt, auch ein Rollback braucht ein Approval. Ist niemand erreichbar, bleibt für aws-01 Weg C.

## Praktische Prüfung

Durchgeführt am 14.12.2026 über Weg A mit ms2 `1.3.0` → `1.2.0` → `1.3.0`, auf temp-01. Die beiden Versionen lassen sich von aussen unterscheiden: `1.3.0` liefert `GET /ms2/openapi/v1.json`, `1.2.0` nicht.

| Schritt | Zeit (UTC) | Nachweis | Ergebnis |
|---|---|---|---|
| Ausgangslage | 08:09 | `https://m324.opten.beer/ms2/openapi/v1.json` | `200`, es läuft `1.3.0` |
| Workflow «Release-PR» mit `ms2`, `1.2.0` | 08:09:16 | [Lauf 49241432097](https://github.com/m324-ap23a-team3/infra/actions/runs/49241432097) | PR [#38](https://github.com/m324-ap23a-team3/infra/pull/38) «ms2 1.2.0 auf temp-01 und aws-01» |
| Review und Merge | 08:09:51 | [#38](https://github.com/m324-ap23a-team3/infra/pull/38) | setzt nur den Tag in `compose.yml` und `ms2.yaml` |
| Deployment temp-01 | 08:09:54 bis 08:10:15 | [Lauf 49241526614](https://github.com/m324-ap23a-team3/infra/actions/runs/49241526614) | grün, «ms2 vorher: …:1.3.0», Smoke Test bestanden |
| Kontrolle | 08:10 | `…/ms2/openapi/v1.json`, `…/ms2/health` | `404` und `200` mit `"datenbank": "ok"`: es läuft `1.2.0` |
| Zurück nach vorne: Workflow mit `ms2`, `1.3.0` | 08:10:39 | [Lauf 49241650550](https://github.com/m324-ap23a-team3/infra/actions/runs/49241650550), PR [#39](https://github.com/m324-ap23a-team3/infra/pull/39) | gemergt 08:11:07 |
| Deployment temp-01 | 08:11:10 bis 08:11:29 | [Lauf 49241728641](https://github.com/m324-ap23a-team3/infra/actions/runs/49241728641) | grün, «ms2 vorher: …:1.2.0», Smoke Test bestanden |
| Kontrolle | 08:11 | `…/ms2/openapi/v1.json` | `200`, es läuft wieder `1.3.0` |

Ergebnis:

- **Der Rollback dauerte rund eine Minute** vom Start des Workflows bis zur laufenden alten Version, das Deployment selbst 21 Sekunden. Im Ernstfall kommt die Zeit für das Review dazu.
- Der Smoke Test hat US1 bis US3 nach beiden Deployments bestanden. Zwischen `1.2.0` und `1.3.0` gibt es keine Migration, die DB war vom Rollback nicht betroffen.
- **Nicht geprüft: aws-01.** Die Instanz war nicht erreichbar (Learner Lab gestoppt), «Deploy aws-01» schlug in beiden Läufen schon beim SSH-Aufbau fehl. Dort wurde nichts verändert. Weg C (`kubectl rollout undo`) ist deshalb ebenfalls ungeprüft.
- Nicht geprüft ist auch ein Rollback über eine Migration hinweg, weil es noch keine zweite Migration gibt.
