---
title: Passwortverwaltung
---

# Passwortverwaltung und sicherheitsrelevante Einstellungen

Diese Dokumentation beschreibt alle sicherheitsrelevanten Variablen beider Stacks (io-backend und io3), die vor dem ersten Start gesetzt werden müssen.

---

## 1. io-backend — sicherheitsrelevante Variablen

Datei: `io-backend/.env`

### Datenbank (PostgreSQL)

| Variable | Pflicht | Beschreibung |
|---|---|---|
| `DATABASE_USER` | ✅ | PostgreSQL-Superuser-Name |
| `DATABASE_PASS` | ✅ | PostgreSQL-Superuser-Passwort — sicheres Passwort verwenden! |

### S3 / MinIO

| Variable | Pflicht | Beschreibung |
|---|---|---|
| `S3_ACCESS_KEY` | ✅ | Root-Benutzername für S3/MinIO — GUID oder sprechender Name |
| `S3_SECRET_KEY` | ✅ | Root-Passwort für S3/MinIO — mindestens 32 Zeichen, zufällig |

### Solr

| Variable | Pflicht | Beschreibung |
|---|---|---|
| `SOLR_TOKEN` | ✅ | API-Token für den Zugriff der Services auf Solr |
| `SOLR_USER` | ✅ | Solr Basic-Auth Benutzername |
| `SOLR_PASS` | ✅ | Solr Basic-Auth Passwort |

### Vektorspeicher

| Variable | Pflicht | Beschreibung |
|---|---|---|
| `QDRANT_API_KEY` | ✅ | API-Key für Qdrant — mindestens 32 Zeichen, zufällig |
| `WEAVIATE_API_KEY` | ✅ | API-Key für Weaviate — mindestens 32 Zeichen, zufällig |

---

## 2. io3 — sicherheitsrelevante Variablen

Datei: `io3/.env`

### Interne Service-Sicherheit

| Variable | Pflicht | Beschreibung |
|---|---|---|
| `SHARED_SECRET` | ✅ | Shared Secret für interne Service-to-Service-Kommunikation — 32 Zeichen HEX |
| `MODULE_SHARED_SECRET` | ✅ | Modul-Secret: Die Dienste senden es bei jedem Modulaufruf, die Module prüfen es — 64 Zeichen HEX, ungleich `SHARED_SECRET`. Siehe [Modul-Secret](#modul-secret) |
| `ENCRYPTION_KEY` | ✅ | Schlüsselring für Datenverschlüsselung at rest — `setup.sh` erzeugt `k1:` + 32 Zeichen HEX. Mit ihm verschlüsseln die Services auch die Sicherheitsdaten, die sie dem Vault senden. Siehe [Schlüssel rotieren](./schluesselrotation.md) |
| `VAULT_ENCRYPTION_KEY` | ➖ | Eigener Schlüsselring des Vault für seine gespeicherten Zugangsdaten — `k1:` + 32 Zeichen HEX. Leer: `ENCRYPTION_KEY` |
| `IDENTITY_ENCRYPTION_KEY` | ✅ | Eigener Schlüsselring des Identity Service für seine gespeicherten Secrets und Signaturschlüssel — `setup.sh` erzeugt `k1:` + 64 Zeichen HEX. Keine Mindestlänge, darf nicht leer sein; empfohlen ist ein langer, zufälliger Wert. Kein Rückfall auf `ENCRYPTION_KEY`: Ohne ihn startet der Identity Service nicht |
| `WORKFLOW_ENCRYPTION_KEY` | ✅ | Schlüsselring des Workflow Service für die Daten sensibler Workflows — `kek-1:` + Base64 von 32 Byte (`openssl rand -base64 32`), jeder Eintrag mit Id, kein Schlüssel gleich `SHARED_SECRET`. Ohne ihn startet der Workflow Service nicht. Siehe [Verschlüsselung und KI-Aufträge](./verschluesselung-und-ki-auftraege.md) |
| `TRANSCRIPTION_ENCRYPTION_KEY` | ✅ | Schlüsselring des AI Transcription Service für Profile mit der Verschlüsselungsrichtlinie `local` — `1:` + Base64 von 32 Byte, jeder Eintrag mit Id. Ohne ihn startet der Dienst nicht |
| `TRANSCRIPTION_AUDIT_PSEUDONYM_KEY` | ➖ | Schlüssel für die Pseudonyme der Benutzer im Audit der AI Transcription — mindestens 32 Byte als Base64. Leer: alle Benutzer erscheinen als „Person“ |
| `CLIENT_SECRET` | ✅ | OAuth2 Client-Secret für inter-Service-Authentifizierung |
| `CLIENT_ID` | ➖ | OAuth2 Client-ID — Default: `IoClient` |

#### Modul-Secret

Dienste rufen Module nur mit dem Modul-Secret auf (`authorization: Bearer <MODULE_SHARED_SECRET>`), die Module lehnen Aufrufe ohne passendes Secret ab. In den Containern heißt der Wert `SERVICE__MODULEGRPC__SHAREDSECRET`; die Compose-Dateien setzen ihn über den Anker `x-moduleGrpcEnv`.

- **Pflicht:** Ohne Wert ruft kein Dienst ein Modul auf. Jeder Modulaufruf scheitert dann mit `MODULE_SECRET_MISSING`.
- **Vault:** Der Vault ruft Module für den Test von Zugangsdaten auf (Verbindungsarten aus Modulen mit Zugangsdaten je Benutzer): beim Speichern durch den Anwender und beim Verbindungstest im Designer. Ohne Modul-Secret startet er zwar, aber jeder dieser Tests scheitert (`USER_CREDENTIAL_TEST_UNAVAILABLE`).
- **Nicht gleich `SHARED_SECRET`:** Die Module kennen nur das Modul-Secret. Bei gleichem Wert starten die Dienste nicht.
- **Nur ASCII:** Der Wert geht als gRPC-Header mit. HEX oder base64 verwenden, z. B. `openssl rand -hex 32`. `setup.sh` erzeugt ihn so und prüft beide Regeln.
- **Gleicher Wert überall:** Alle Dienste und alle Module bekommen denselben Wert, auch Kundenmodule und Module aus eigenen Override-Dateien. YAML-Anker gelten nur innerhalb einer Datei; eigene Module brauchen die Zeile deshalb selbst:

  ```yaml
  environment:
    SERVICE__MODULEGRPC__SHAREDSECRET: "${MODULE_SHARED_SECRET}"
  ```

- **Ändern (Rotation):** Neuen Wert in `io3/.env` eintragen, danach Dienste und Module neu starten (`docker compose up -d` im Verzeichnis `io3` und in jedem Override). Bis alle neu gestartet sind, scheitern Modulaufrufe.

> [!WARNING]
> `ENCRYPTION_KEY`, `VAULT_ENCRYPTION_KEY`, `IDENTITY_ENCRYPTION_KEY`, `WORKFLOW_ENCRYPTION_KEY` und `TRANSCRIPTION_ENCRYPTION_KEY` nach der Inbetriebnahme nie einfach ersetzen, sondern nur per Rotation wechseln: neuen Schlüssel links in den Ring, neu starten, auf die Meldung im Log warten, alten entfernen. Siehe [Schlüssel rotieren](./schluesselrotation.md). Bestehende Installationen lassen `VAULT_ENCRYPTION_KEY` leer: Der Vault hat seine Zugangsdaten bisher mit dem `ENCRYPTION_KEY` verschlüsselt, mit einem neuen Wert wären sie nicht mehr lesbar.
>
> `IDENTITY_ENCRYPTION_KEY` setzt eine bestehende Installation einmal, und zwar vor dem ersten Start eines Identity Service mit IO3-3489: Dieser Start stellt die gespeicherten Secrets auf den Schlüssel um. Lief ein Identity Service mit IO3-3489 schon ohne eigenen Schlüssel, hat er den `ENCRYPTION_KEY` verwendet; dann diesen Wert eintragen. Danach gilt dasselbe wie für die anderen Schlüssel: Mit einem ersetzten Wert startet der Identity Service zwar, kann aber keine Tokens mehr ausstellen, und Anmeldungen schlagen fehl. Gewechselt wird nur per Rotation.

### Standard-Admin-Zugang

| Variable | Pflicht | Beschreibung |
|---|---|---|
| `DEFAULT_USER` | ✅ | Benutzername des initialen Admin-Accounts |
| `DEFAULT_PASS` | ✅ | Passwort des initialen Admin-Accounts — **sofort nach erstem Login ändern!** |
| `DEFAULT_VALIDITY_PERIOD` | ➖ | Token-Gültigkeit in Sekunden — Default: `86400` |

### Datenbank (identisch zu io-backend)

| Variable | Pflicht | Beschreibung |
|---|---|---|
| `DATABASE_USER` | ✅ | Identisch zur io-backend `.env` |
| `DATABASE_PASS` | ✅ | Identisch zur io-backend `.env` |
| `DATABASE_SERVER` | ✅ | Hostname/IP des PostgreSQL-Servers |

### S3 / MinIO (identisch zu io-backend)

| Variable | Pflicht | Beschreibung |
|---|---|---|
| `S3_ACCESS_KEY` | ✅ | Identisch zur io-backend `.env` |
| `S3_SECRET_KEY` | ✅ | Identisch zur io-backend `.env` |
| `S3_BUCKET_NAME_PREFIX` | ✅ | Präfix für alle S3-Buckets — muss instanzweit eindeutig sein (z. B. `io3`) |

### Solr (identisch zu io-backend)

| Variable | Pflicht | Beschreibung |
|---|---|---|
| `SOLR_TOKEN` | ✅ | Identisch zur io-backend `.env` |
| `SOLR_USER` | ✅ | Identisch zur io-backend `.env` |
| `SOLR_PASS` | ✅ | Identisch zur io-backend `.env` |

### Vektorspeicher (identisch zu io-backend)

| Variable | Pflicht | Beschreibung |
|---|---|---|
| `QDRANT_API_KEY` | ✅ | Identisch zur io-backend `.env` |
| `WEAVIATE_API_KEY` | ✅ | Identisch zur io-backend `.env` |

### E-Mail-Versand (Microsoft Graph)

| Variable | Pflicht | Beschreibung |
|---|---|---|
| `SMTP_GRAPH_TENANT_ID` | ✅ | Tenant-ID der Microsoft Entra ID Anwendung |
| `SMTP_GRAPH_CLIENT_ID` | ✅ | Client-ID der Microsoft Entra ID Anwendung |
| `SMTP_GRAPH_CLIENT_SECRET` | ✅ | Client-Secret der Microsoft Entra ID Anwendung |
| `SMTP_PROFILE_FROM_ADDRESS` | ✅ | Absenderadresse für E-Mails |
| `SMTP_BLOCKED_REPORT_RECIPIENTS` | ✅ | Empfänger für Blocked-Reports |
| `SMTP_PROFILE_FROM_NAME` | ➖ | Absenderprofil-Name — Default: `service-default` |
| `SMTP_PROFILE_FROM_DISPLAYNAME` | ➖ | Anzeigename des Absenders — Default: `ACTIWARE.IO` |
| `SMTP_PROFILE_FROM_TRANSPORT` | ➖ | Versandart — Default: `MicrosoftGraph` |

### KI-Integration (optional)

| Variable | Pflicht | Beschreibung |
|---|---|---|
| `AI_API_KEY` | ➖ | API-Key für den KI-Provider (OpenAI, Azure, Anthropic, Mistral etc.) |
| `AI_PROVIDER` | ➖ | KI-Provider — Default: `openai` |
| `AI_MODEL` | ➖ | KI-Modell |
| `MISTRAL_API_KEY` | ➖ | API-Key für Mistral OCR |
| `MISTRAL_OCR_MODEL` | ➖ | Mistral OCR-Modell — Default: `mistral-ocr-latest` |

---

## 3. Vorgehen vor dem ersten Start

**Empfohlen:** `./setup.sh` im Repository-Wurzelverzeichnis ausführen. Das Skript fragt die Eckdaten ab, schlägt Kennwörter und Schlüssel in der Länge und dem Format der Empfehlungen aus Abschnitt 4 vor (Bestätigung oder eigene Eingabe möglich), schreibt beide `.env`-Dateien und legt `INSTALLATIONSNACHWEIS.md` an. Diese Datei enthält alle Kennwörter im Klartext: sichern, dann löschen.

**Manuell:**

1. `cp io-backend/.env.example io-backend/.env`
2. `cp io3/.env.example io3/.env`
3. Alle mit ✅ markierten Variablen in beiden Dateien befüllen
4. Alle Platzhalter (`<PASSWORD>`, `<KEY>`, `<USERNAME>` etc.) ersetzen
5. Zertifikate bereitstellen — siehe [https-umstellung.md](./https-umstellung.md)
6. io-backend starten, dann io3 starten

---

## 4. Empfehlungen zur Passwortsicherheit

- `SHARED_SECRET`, `ENCRYPTION_KEY` und `VAULT_ENCRYPTION_KEY`: mindestens 32 Zeichen, HEX-Format — Generator: https://www.browserling.com/tools/random-hex
- `IDENTITY_ENCRYPTION_KEY`: keine Mindestlänge, darf nicht leer sein. Empfohlen ist ein langer, zufälliger Wert, z. B. `openssl rand -hex 32`
- `MODULE_SHARED_SECRET`: 64 Zeichen HEX (`openssl rand -hex 32`) oder base64, nie gleich `SHARED_SECRET`
- `WORKFLOW_ENCRYPTION_KEY`, `TRANSCRIPTION_ENCRYPTION_KEY` und `TRANSCRIPTION_AUDIT_PSEUDONYM_KEY`: genau 32 Zufallsbytes als Base64 (`openssl rand -base64 32`, 44 Zeichen). Den `WORKFLOW_ENCRYPTION_KEY` nie im selben Backup wie die Datenbank ablegen
- `S3_ACCESS_KEY`: GUID oder sprechender Name — Generator: https://www.guidgenerator.com
- `S3_SECRET_KEY`: mindestens 32 Zeichen, HEX oder zufällig
- `DATABASE_PASS`, `CLIENT_SECRET`, `QDRANT_API_KEY`, `WEAVIATE_API_KEY`: mindestens 20 Zeichen, Groß-/Kleinbuchstaben, Zahlen, Sonderzeichen
- `DEFAULT_PASS`: nach dem ersten Login **sofort** im System ändern
- Passwörter und Tokens **niemals** unverschlüsselt übertragen oder in Git einchecken
- Passwörter sicher verwahren — z. B. in einem zentralen Secret Manager oder Passwortmanager

> [!IMPORTANT]
> Die `.env`-Dateien enthalten Klartext-Secrets und dürfen **niemals** in ein Git-Repository eingecheckt werden. Nur die `.env.example`-Dateien sind für Git bestimmt.

---

Weitere Details zur Konfiguration: [administratoren-doku.md](./administratoren-doku.md)
