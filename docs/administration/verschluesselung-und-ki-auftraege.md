---
title: Verschlüsselung und KI-Aufträge
---

# Verschlüsselung und KI-Aufträge

Diese Seite beschreibt die Schlüssel des Workflow Service und des AI Transcription Service sowie die KI- und Berichts-Aufträge des Workflow Service in der Docker-Vorlage. Die Werte stehen in `io3/.env`, die Compose-Datei `io3/services.docker-compose.yml` reicht sie an die Container weiter.

## Überblick

| Variable in `io3/.env` | Pflicht | Im Container | Zweck |
|---|---|---|---|
| `WORKFLOW_ENCRYPTION_KEY` | ✅ | `SERVICE__ENCRYPTION__KEYRING` (Workflow) | Schlüsselring der Hauptschlüssel für die Daten sensibler Workflows, `kek-1:<Base64>` |
| `TRANSCRIPTION_ENCRYPTION_KEY` | ✅ | `SERVICE__ENCRYPTION__KEYRING` (AI Transcription) | Schlüsselring der Hauptschlüssel für Aufträge mit der Verschlüsselungsrichtlinie `local`, `1:<Base64>` |
| `TRANSCRIPTION_AUDIT_PSEUDONYM_KEY` | ➖ | `SERVICE__AUDIT__PSEUDONYMKEY` (AI Transcription) | Pseudonyme der Benutzer im Audit; leer: alle Benutzer erscheinen als „Person“ |
| `WORKFLOW_AI_JOBS_ENABLED` | ➖ | `SERVICE__AIJOBS__ENABLED` (Workflow) | KI-Aufträge abarbeiten, Standard `true` |
| `WORKFLOW_REPORT_JOBS_ENABLED` | ➖ | `SERVICE__REPORTJOBS__ENABLED` (Workflow) | Berichts-Aufträge abarbeiten, Standard `true` |

`setup.sh` erzeugt die drei Schlüssel für neue Installationen (32 Zufallsbytes als Base64, die beiden Hauptschlüssel mit Id `kek-1:` bzw. `1:`) und schreibt sie in `INSTALLATIONSNACHWEIS.md`. Von Hand: `openssl rand -base64 32`. Ein gültiger Schlüssel hat 44 Zeichen und endet auf `=`. Beide Hauptschlüssel sind Schlüsselringe; Format und Rotation stehen unter [Schlüssel rotieren](./schluesselrotation.md). Eine `.env` aus der Zeit vor den Ringen stellt `./setup.sh --migrate-keyring` um.

> [!WARNING]
> Workflow Service und AI Transcription Service starten nicht, wenn ihr Schlüssel leer oder ungültig ist. Bestehende Installationen tragen beide Schlüssel deshalb **vor** dem Update in `io3/.env` ein, siehe [Update einer bestehenden Installation](#update-einer-bestehenden-installation).

## Schlüssel des Workflow Service

Vorgänge eines Workflows, der als „enthält sensible Daten“ markiert ist, speichert der Workflow Service verschlüsselt: Feldwerte, Kommentare, Dateinamen, Variablen, Benachrichtigungen und die Eingaben und Ergebnisse der KI-Aufträge. Namen von Feldern, Ids, Status und Zeitpunkte bleiben lesbar. Jeder sensible Vorgang bekommt einen eigenen Datenschlüssel, den der Dienst mit dem Hauptschlüssel aus `WORKFLOW_ENCRYPTION_KEY` einwickelt (AES-256-GCM). Der Hauptschlüssel steht nie in der Datenbank.

Regeln:

- **Format:** Schlüsselring `kek-2:<Base64>,kek-1:<Base64>`, jeder Eintrag mit Id und Base64 von genau 32 Byte. Ein anderer Wert verhindert den Start.
- **Eigener Wert:** Kein Schlüssel gleich `SHARED_SECRET`, sonst startet der Dienst nicht.
- **Nie einfach ersetzen oder entfernen:** Ohne den Schlüssel sind die Daten der sensiblen Vorgänge verloren. Es gibt keinen Notzugang. Für einen Wechsel gibt es die [Rotation](./schluesselrotation.md).
- **Getrennt sichern:** Den Schlüssel so aufbewahren, dass er zu jeder Datenbanksicherung auffindbar bleibt, aber nie im selben Backup wie die Datenbank. Wer beides hat, liest alles.
- **Gleicher Schlüsselring überall:** Laufen mehrere Instanzen des Workflow Service, bekommen alle dieselben Schlüssel.

Fehlt der Schlüssel eines Vorgangs, antwortet der Dienst mit dem Fehlercode `WORKFLOW_ENCRYPTION_UNAVAILABLE`. Listen und Hintergrundläufe lassen solche Vorgänge aus und schreiben eine Warnung ins Log. Wird ein Projekt gelöscht, überschreibt der Dienst die Datenschlüssel seiner sensiblen Vorgänge; die Werte sind danach auch in älteren Sicherungen nicht mehr lesbar.

Vorgänge, die vor der Verschlüsselung als sensibel gestartet wurden, bleiben unverschlüsselt.

### Rotation des Workflow-Schlüssels

Neuen Schlüssel links eintragen (`WORKFLOW_ENCRYPTION_KEY=kek-2:<neu>,kek-1:<alt>`), `docker compose up -d io-workflow-service`, auf `Key 'kek-1': no data keys left` im Log warten, dann `kek-1` entfernen. Die Einzelheiten stehen unter [Schlüssel rotieren](./schluesselrotation.md).

Gelangt ein Schlüssel nach außen, genügt die Rotation nicht: Mit dem alten Schlüssel und einer alten Sicherung lassen sich die Datenschlüssel darin öffnen. Ein Neuverschlüsseln aller Werte ist noch nicht automatisiert (IO3-3811).

## Schlüssel des AI Transcription Service

Der Hauptschlüssel `TRANSCRIPTION_ENCRYPTION_KEY` gilt für Transkriptionsprofile mit der Verschlüsselungsrichtlinie `local`. Dann verschlüsselt der Dienst Audio, Abschnitte und Transkript jedes Auftrags im S3-Speicher mit einem eigenen Auftragsschlüssel, den der Hauptschlüssel einwickelt.

- **Format:** Schlüsselring `2:<Base64>,1:<Base64>`, jeder Eintrag mit Id und Base64 von genau 32 Byte. Ein leerer oder fehlerhafter Wert verhindert den Start.
- **Nie einfach ersetzen oder entfernen:** Ohne ihn sind alle damit verschlüsselten Aufträge unlesbar. Er gehört in die Sicherung der Secrets.

**Rotation:** Neuen Schlüssel links eintragen (`TRANSCRIPTION_ENCRYPTION_KEY=2:<neu>,1:<alt>`) und den Dienst neu starten. Er wickelt die vorhandenen Auftragsschlüssel einmal nach dem Start mit dem neuen Hauptschlüssel neu ein und meldet `Master key '1': no job keys left`; danach `1` entfernen. Einzelheiten unter [Schlüssel rotieren](./schluesselrotation.md).

**Pseudonym-Schlüssel:** `TRANSCRIPTION_AUDIT_PSEUDONYM_KEY` macht aus jedem Benutzer im Audit ein gleichbleibendes Pseudonym wie „Person 3F9A2C1B“. Ohne Wert erscheinen alle Benutzer nur als „Person“. Mindestens 32 Byte als Base64; ein neuer Wert gibt allen Benutzern neue Pseudonyme, Daten gehen dabei nicht verloren.

## KI-Aufträge und Berichts-Aufträge des Workflow Service

**KI-Aufträge:** Die Regel-Aktionen „KI ausführen“ und „KI-Transition“ warten nicht auf die KI. Sie legen einen Auftrag in der Tabelle `workflow_ai_jobs` an, ein Worker im Workflow Service führt ihn aus und schreibt das Ergebnis zurück. Agenten laufen im AiChat (Port `…007`, `SERVICE__ENDPOINTS__AICHATSERVICE__*`), Prompt Functions in den AI Agent Functions (Port `…016`, Anker `x-aiAgentFunctionsEnv`). Der Aufruf läuft im Namen des Benutzers, der die Regel ausgelöst hat.

**Berichts-Aufträge:** Am Ende eines Vorgangs kann der Workflow einen Bericht erzeugen: eine Seite in Docs, eine Mail mit der `.md`-Datei oder ein Dokument an einem Objekt. Diese Aufträge stehen in `workflow_report_jobs` und laufen über einen eigenen Worker.

Beide Worker sind im Dienst standardmäßig aus, die Vorlage schaltet sie ein (`WORKFLOW_AI_JOBS_ENABLED=true`, `WORKFLOW_REPORT_JOBS_ENABLED=true`), weil alle beteiligten Dienste zur Vorlage gehören. Voraussetzungen:

- AiChat, AI Agent Functions, Docs, SDK Service, Notification, Object Storage und Project Service laufen.
- Der KI-Provider ist im Vault Service eingerichtet (Designer > Maintenance > Services).
- Der Identity Service (ab 3.0.9) erlaubt dem Workflow Service Delegations-Tokens für `vault`, `docs` und `object-storage`. Die eingebaute Voreinstellung tut das. Wer `SERVICE__DELEGATION__REQUESTERS` am `io-identity-service` selbst setzt, ersetzt die Voreinstellung und muss `workflow=vault,object-storage,docs` aufnehmen.

Steht ein Worker auf `false`, reihen sich die Aufträge ein und warten, bis er wieder eingeschaltet ist; es geht nichts verloren. Nach einer Änderung in `io3/.env`: `docker compose up -d io-workflow-service`.

Feinsteuerung: Beim `io-workflow-service` stehen die übrigen Stellschrauben auskommentiert mit ihren Standardwerten (`SERVICE__AIJOBS__MAXPARALLEL`, `…__INTERVALSECONDS`, `…__LEASESECONDS`, `…__RETENTIONDAYS` und dieselben für `SERVICE__REPORTJOBS__`). Fertige Aufträge werden nach 90 Tagen gelöscht.

Häufige Fehlercodes im Auftrag (`last_error`) oder im Regel-Audit:

| Code | Bedeutung |
|---|---|
| `AI_NO_ACTING_USER` | Kein Benutzer hat die Regel ausgelöst (Lauf des Dienstes, App-Token): die Aktion tut nichts, die Regel läuft weiter |
| `DELEGATION_REFUSED` | Der Identity Service stellt kein Delegations-Token aus: `SERVICE__DELEGATION__REQUESTERS` prüfen |
| `AI_ATTEMPTS_EXHAUSTED` | Der Auftrag kam trotz Wiederholungen immer wieder zurück und wurde aufgegeben |
| `AI_RESULT_DISCARDED` | Der Vorgang hat den Status verlassen, bevor die Antwort kam; das Ergebnis wurde verworfen |

## Update einer bestehenden Installation

1. In `io3/.env` die neuen Variablen aus `io3/.env.example` ergänzen: `WORKFLOW_ENCRYPTION_KEY=kek-1:<schlüssel>`, `TRANSCRIPTION_ENCRYPTION_KEY=1:<schlüssel>`, optional `TRANSCRIPTION_AUDIT_PSEUDONYM_KEY`, `WORKFLOW_AI_JOBS_ENABLED` und `WORKFLOW_REPORT_JOBS_ENABLED`. Die Schlüssel mit `openssl rand -base64 32` erzeugen und sicher ablegen.
2. Lief der AI Transcription Service schon mit einem eigenen Hauptschlüssel (`SERVICE__ENCRYPTION__MASTERKEYS__1` aus einer eigenen Override-Datei), genau diesen Wert als `TRANSCRIPTION_ENCRYPTION_KEY=1:<wert>` eintragen. Eine `.env`, die schon `WORKFLOW_ENCRYPTION_KEY_ID` oder Schlüssel ohne Id enthält, stellt `./setup.sh --migrate-keyring` um.
3. Dienste aktualisieren: `docker compose pull && docker compose up -d` im Verzeichnis `io3`.
4. Prüfen: `docker compose logs io-workflow-service | grep -i "key ring"` zeigt „Encryption key ring: 1 key(s), active key kek-1“.

Wer die KI-Aufträge noch nicht nutzen will, setzt vor Schritt 3 `WORKFLOW_AI_JOBS_ENABLED=false`.
