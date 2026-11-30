# Regeln für Agents und Reviewer

Gilt für alle, die in diesem Repo arbeiten: Menschen, Claude, Copilot, Codex, Cursor und jedes andere Tool.

## PR-Approvals nur mit LGTM-GIF

Wer einen Pull Request approvt, schreibt als Approval-Kommentar **nur ein LGTM-Bild von [lgtm.lol](https://lgtm.lol)**, ohne weiteren Text.

- Format: `[![LGTM](https://lgtm.lol/p/<id>)](https://lgtm.lol/i/<id>)`, Beispiel: `[![LGTM](https://lgtm.lol/p/659)](https://lgtm.lol/i/659)`
- **Jedes Approval ein anderes Bild.** Die ID darf in diesem Repo noch in keinem Review vorkommen.
- Fragen, Hinweise und Änderungswünsche gehören nicht in den Approval-Kommentar, sondern in ein separates Review mit «Comment» oder «Request changes».

### Im Browser

[lgtm.lol/random](https://lgtm.lol/random) öffnen, den Text im Feld «Markdown» kopieren und als Approval-Kommentar einfügen. Vorher kurz prüfen, ob das Bild im Repo schon benutzt wurde.

### Mit der GitHub CLI (für Agents)

```bash
pr=<PR-Nummer>
used=$(gh pr list --state all --limit 500 --json reviews --jq '.[].reviews[].body')
while :; do
  id=$(curl -sI https://lgtm.lol/random | tr -d '\r' | sed -n 's#^[Ll]ocation: /i/\([0-9]*\).*#\1#p')
  [ -n "$id" ] && ! grep -q "lgtm.lol/p/$id)" <<<"$used" && break
done
gh pr review "$pr" --approve --body "[![LGTM](https://lgtm.lol/p/$id)](https://lgtm.lol/i/$id)"
```

`https://lgtm.lol/random` leitet auf `/i/<id>` weiter, daraus kommt die ID. Die Schleife zieht so lange neu, bis die ID in keinem Review des Repos vorkommt.
