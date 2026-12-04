---
title: Schlüssel rotieren
---

# Schlüssel der Datenbank-Verschlüsselung rotieren

Fünf Schlüssel in `io3/.env` verschlüsseln Daten in den Datenbanken der Dienste (IO3-4348). Jeder ist ein **Schlüsselring**: Ein neuer Schlüssel kommt dazu, die Dienste verschlüsseln alles mit ihm neu, danach fällt der alte weg. Daten gehen dabei nicht verloren, und niemand muss sich neu anmelden.

| Variable in `io3/.env` | Dienst | Was er verschlüsselt | Format eines Eintrags |
|---|---|---|---|
| `ENCRYPTION_KEY` | Project Service (und Vault, siehe unten) | Security-Variablen, Passwörter der Protection Labels, Schlüssel der Repositories, Vault-Einträge, System-Vault, die zugehörigen Stände der Versionshistorie | `<id>:<beliebiger Wert>`, z. B. `k1:<openssl rand -hex 16>` |
| `VAULT_ENCRYPTION_KEY` (leer: `ENCRYPTION_KEY`) | Vault Service | gespeicherte Zugangsdaten, Tokens, MCP-Registrierungen | `<id>:<beliebiger Wert>` |
| `IDENTITY_ENCRYPTION_KEY` | Identity Service | LDAP- und OIDC-Secrets, private Signaturschlüssel, Keytab, Erstpasswörter offener Benachrichtigungen; App-Secrets (HMAC); Refresh-Tokens | `<id>:<beliebiger Wert>`, z. B. `k1:<openssl rand -hex 32>` |
| `WORKFLOW_ENCRYPTION_KEY` | Workflow Service | Datenschlüssel sensibler Workflow-Vorgänge | `<id>:<openssl rand -base64 32>`, Id Pflicht |
| `TRANSCRIPTION_ENCRYPTION_KEY` | AI Transcription Service | Auftragsschlüssel verschlüsselter Aufträge | `<id>:<openssl rand -base64 32>`, Id Pflicht |

## Das Format

```bash
ENCRYPTION_KEY=k2:<neuer Schlüssel>,k1:<alter Schlüssel>
```

- Einträge werden durch `,` getrennt. Ein Eintrag ist `<id>:<schlüssel>`, die Id besteht aus `A-Z a-z 0-9 _ -` und hat höchstens 32 Zeichen.
- Der **erste** Eintrag ist aktiv: Mit ihm verschlüsselt der Dienst neue Werte. Die übrigen entschlüsseln nur noch.
- Ein Eintrag ohne Id ist ein Schlüssel aus der Zeit vor den Ringen. So steht bei bestehenden Installationen heute `ENCRYPTION_KEY`, `VAULT_ENCRYPTION_KEY` und `IDENTITY_ENCRYPTION_KEY` in der `.env`, und so funktioniert er unverändert weiter. Bei der ersten Rotation bleibt er ohne Id hinten stehen: `k2:<neu>,<alt>`.
- Ein alter Schlüssel, der ein `,` enthält, lässt sich nicht in einen Ring übernehmen. Einer, der selbst wie `abc:def` aussieht, wird als `:abc:def` eingetragen (führender Doppelpunkt). Die von `setup.sh` erzeugten Schlüssel betrifft beides nicht.
- Workflow Service und AI Transcription Service verlangen in jedem Eintrag eine Id und Base64 von genau 32 Byte.
- Ein Ring, der sich nicht lesen lässt, verhindert den Start des Dienstes. Die Meldung nennt Variable, Position und Id, nie den Schlüssel.

Neue Installationen bekommen von `setup.sh` gleich Einträge mit Id (`k1:…`, `kek-1:…`, `1:…`). Bestehende Installationen stellen die `.env` einmal um:

```bash
./setup.sh --migrate-keyring
```

Das ändert nur `WORKFLOW_ENCRYPTION_KEY` (jetzt `kek-1:<schlüssel>`) und `TRANSCRIPTION_ENCRYPTION_KEY` (jetzt `1:<schlüssel>`) und entfernt `WORKFLOW_ENCRYPTION_KEY_ID`, `WORKFLOW_ENCRYPTION_ACTIVE_KEY_ID`, `WORKFLOW_ENCRYPTION_KEY_2(_ID)`, `TRANSCRIPTION_ENCRYPTION_ACTIVE_KEY_ID` und `TRANSCRIPTION_ENCRYPTION_KEY_2`. Vorher sichert es die Datei als `io3/.env.bak-<Zeitstempel>`. Ein zweiter Aufruf ändert nichts. Ohne die Umstellung starten Workflow Service und AI Transcription Service nach dem Update nicht und nennen den Grund im Log.

## Rotation Schritt für Schritt

1. **Neuen Schlüssel erzeugen** (`openssl rand -hex 32` bzw. `openssl rand -base64 32` für Workflow und AI Transcription) und **links** eintragen, mit einer neuen Id:

   ```bash
   ENCRYPTION_KEY=k2:<neu>,<alt>          # erste Rotation: der alte Schlüssel hat noch keine Id
   ENCRYPTION_KEY=k3:<neu>,k2:<alt>       # jede weitere Rotation
   WORKFLOW_ENCRYPTION_KEY=kek-2:<neu>,kek-1:<alt>
   TRANSCRIPTION_ENCRYPTION_KEY=2:<neu>,1:<alt>
   ```

2. **Neu starten:** `cd io3 && docker compose up -d`. Bei `ENCRYPTION_KEY` startet der Vault Service vor oder mit dem Project Service, denn der Vault liest die Sicherheitsdaten, die der Project Service beim Publish schickt, mit demselben Ring. `docker compose up -d` erledigt das in einem Zug.
3. **Auf das Log warten.** Nach dem Start verschlüsselt jeder Dienst im Hintergrund alles neu, was noch am alten Schlüssel hängt, und meldet je altem Eintrag:

   | Dienst | Meldung, wenn der alte Schlüssel weg darf |
   |---|---|
   | Project Service | `Key '…': no values left. It can be removed from SERVICE__SECURITY__CRYPTKEY.` |
   | Vault Service | `Key '…': no values left. It can be removed from SERVICE__SECURITY__ENCRYPTIONKEY.` |
   | Identity Service | `Key '…': no values left. It can be removed from SERVICE__SECURITY__IDENTITYENCRYPTIONKEY.` |
   | Workflow Service | `Key '…': no data keys left. It can be removed from SERVICE__ENCRYPTION__KEYRING.` |
   | AI Transcription Service | `Master key '…': no job keys left. It can be removed from SERVICE__ENCRYPTION__KEYRING.` |

   Steht stattdessen `… values left` (bzw. `data key(s) left`, `job key(s) left`), hängen noch Werte am alten Schlüssel: Sie werden beim nächsten Start erneut versucht, und das Log nennt die betroffenen Datensätze.

   Für den Befehl, der die Meldungen findet, etwa `docker compose logs io-project-service | grep "Key '"`.

4. **Identity Service, zusätzlich:**
   - **App-Secrets** sind Hashes und lassen sich nicht umschlüsseln. Sie werden beim nächsten erfolgreichen Login der App mit dem neuen Schlüssel neu gehasht. Bis dahin meldet jeder Start `Secret of application <Name> (<Id>) is still hashed with key …`, und die Meldung oben lautet `… values and … application secrets left`. Einer App, die sich nicht mehr anmeldet, im Designer ein neues Secret geben. Wird der alte Schlüssel trotzdem entfernt, kann sich eine solche App nicht mehr anmelden; der Start meldet sie dann mit `… the application cannot sign in until a new secret is set`.
   - **Refresh-Tokens** gelten, solange ihr Schlüssel im Ring steht; niemand muss sich neu anmelden. Nach dem Entfernen des alten Schlüssels melden sich Anwender, deren Refresh-Token noch mit ihm signiert ist, neu an. Wer das vermeiden will, wartet zusätzlich die längste Laufzeit der Refresh-Tokens ab.
5. **Alten Eintrag entfernen** und noch einmal `docker compose up -d`.
6. **Alten Schlüssel aufbewahren**, getrennt von den Datenbanksicherungen, solange eine Sicherung existiert, die mit ihm verschlüsselt ist. Ohne ihn ist eine solche Sicherung nicht mehr lesbar.

Laufen mehrere Instanzen eines Dienstes (nicht in dieser Docker-Vorlage), den neuen Schlüssel zuerst **hinten** anfügen (`<alt>,k2:<neu>`), auf allen Instanzen ausrollen und erst dann nach vorn tauschen. Sonst schreibt eine schon umgestellte Instanz Werte, die eine noch alte nicht lesen kann.

## Grenzen

- **Solution-Export:** Pakete enthalten Security-Variablen als Geheimtext. Ein Paket, das vor dem Entfernen eines Schlüssels exportiert wurde, bringt nach dem Import unlesbare Werte mit; die Variablen dann neu setzen. Zwischen zwei Installationen ist das genauso.
- **Undo des Assistenten:** Das Undo eines Repositorys mit eigenem Schlüssel auf einen Stand von vor der Rotation scheitert nach dem Entfernen des alten Schlüssels mit einem Fehler. Die Versionshistorie der Labels und Repositories wird dagegen mit umgeschlüsselt.
- **Testspeicher des Vault** in Redis wird nicht umgeschlüsselt; seine Einträge laufen nach 15 Minuten ab.
- **Gelangt ein Schlüssel nach außen**, genügt die Rotation für Sicherungen nicht: Mit dem alten Schlüssel und einer alten Sicherung lässt sich diese Sicherung lesen.
