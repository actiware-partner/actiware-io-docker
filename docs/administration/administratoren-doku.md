---
title: Administration
---

# Administratoren-Dokumentation

Diese Dokumentation richtet sich an IT-Techniker und Administratoren, die die ACTIWARE.IO Docker-Umgebung betreiben und verwalten.

---

## 1. Compose-Dateien Übersicht

Die Umgebung ist in zwei voneinander getrennte Stacks aufgeteilt:

### io-backend (`io-backend/`)

| Datei | Inhalt |
|---|---|
| `docker-compose.yml` | Hauptdatei — startet alle Infrastruktur-Dienste |
| `base.yml` | Basis-Service-Definitionen (Logging, TLS-Mounts) |
| `.env.example` | Vorlage für die `.env` Datei |

Enthaltene Dienste: `postgres`, `redis`, `solr`, `s3`, `qdrant`, `weaviate`, `reranker-transformers`

### io3 (`io3/`)

| Datei | Inhalt |
|---|---|
| `docker-compose.yml` | Hauptdatei — inkludiert alle drei Teil-Stacks |
| `clients.docker-compose.yml` | Web-Clients (`io-client-web`, `io-client-designer`) |
| `services.docker-compose.yml` | Alle Backend-Services (20 Services) |
| `modules.docker-compose.yml` | Module (`io-module-core`, `io-module-output-manager`) |
| `base.yml` | Basis-Service-Definitionen (Logging, TLS-Mounts) |
| `.env.example` | Vorlage für die `.env` Datei |

> Der `docker-compose.yml` im `io3/`-Verzeichnis inkludiert automatisch alle drei Teil-Stacks — es reicht, `docker compose up -d` im `io3/`-Verzeichnis auszuführen.

---

## 2. Startreihenfolge

> [!IMPORTANT]
> Der io-backend-Stack **muss zuerst** gestartet und betriebsbereit sein, bevor io3 gestartet wird.

```bash
# Schritt 1: Backend starten
cd io-backend
docker compose up -d

# Schritt 2: Status prüfen
docker compose ps

# Schritt 3: io3 starten
cd ../io3
docker compose up -d
```

### Interne Abhängigkeiten im io-backend

| Service | Wartet auf |
|---|---|
| `weaviate` | `reranker-transformers` |
| alle anderen | unabhängig, starten parallel |

### Interne Abhängigkeiten im io3

Alle Services warten auf `io-identity-service` (`condition: service_started`).
`io-client-web` wartet zusätzlich auf `io-bff-client-service`.

---

## 3. Environments stoppen

```bash
# io3 stoppen
cd io3
docker compose down

# Backend stoppen
cd ../io-backend
docker compose down
```

> [!CAUTION]
> `docker compose down` entfernt die Container, aber **nicht** die Volumes (Datenbankdaten, S3-Daten etc. bleiben erhalten). Für eine vollständige Bereinigung: `docker compose down -v`

---

## 4. Environments aktualisieren

```bash
# 1. Neue Images ziehen
docker compose pull

# 2. Container neu erstellen und starten
docker compose up -d
```

### Anmelden an der Registry

Die Release-Images (Tags `3.x.y` und `3-latest`) liegen privat in `hub.actiware.de/actiware-io`. Zum Herunterladen brauchen Sie:

- Zugangsdaten (Benutzer und Passwort) für `hub.actiware.de`, die ACTIWARE an Partner vergibt

Melden Sie sich auf jedem Host einmal an. Das Passwort wird über stdin übergeben, damit es nicht in der Shell-Historie oder in der Prozessliste landet:

```bash
echo "$HUB_PASSWORD" | docker login hub.actiware.de -u <benutzername> --password-stdin
```

Danach funktioniert `docker compose pull` mit den Standard-Images. Preview- und Prototyp-Images bleiben in `ghcr.io/actiware-io` und gehören nicht zu den Release-Images.

### Image-Versionen steuern

Jeder Service-Image-Pfad ist vollständig über eine ENV-Variable in der `.env` steuerbar — inkl. Registry, Image-Name und Tag:

```dotenv
# Standard (hub.actiware.de/actiware-io, Anmeldung nötig)
VERSION_IO_SERVICE_PROJECT=hub.actiware.de/actiware-io/io-project-service:3-latest

# Private Registry
VERSION_IO_SERVICE_PROJECT=myregistry.example.com/io-project-service:3.1.0

# Infrastruktur-Images
VERSION_IO_BACKEND_POSTGRES=postgres:18
VERSION_IO_BACKEND_REDIS=redis:8
```

Alle verfügbaren Image-Variablen sind in den jeweiligen `.env.example`-Dateien vollständig aufgeführt.

> Nach Änderung einer Image-Variable: `docker compose pull && docker compose up -d`

### Update auf Dienste mit Modul-Secret

Ab diesem Stand rufen die Dienste Module nur noch mit `MODULE_SHARED_SECRET` auf, und die Module prüfen es. Ohne Wert schlagen alle Modulaufrufe mit `MODULE_SECRET_MISSING` fehl. Reihenfolge beim Update im Verzeichnis `io3`:

1. `MODULE_SHARED_SECRET` in `io3/.env` setzen (`openssl rand -hex 32`, nicht gleich `SHARED_SECRET`), siehe [Passwortverwaltung](./passwortverwaltung.md#modul-secret).
2. Dienste aktualisieren:

   ```bash
   docker compose pull
   docker compose up -d $(docker compose config --services | grep -v '^io-module-')
   ```

3. Module aktualisieren: `docker compose up -d`. Module aus eigenen Override-Dateien, auch Kundenmodule, bekommen vorher `SERVICE__MODULEGRPC__SHAREDSECRET: "${MODULE_SHARED_SECRET}"` und werden danach neu gestartet.

Wird das Modul-Secret später geändert, Dienste und Module neu starten (`docker compose up -d`).

### Update auf Dienste mit verschlüsselten sensiblen Workflows und KI-Aufträgen

Der Workflow Service verschlüsselt die Daten sensibler Workflows und führt KI- und Berichts-Aufträge aus, der AI Transcription Service verschlüsselt Aufträge mit der Richtlinie `local`. Beide starten nur mit ihrem Schlüssel. Reihenfolge beim Update im Verzeichnis `io3`:

1. `WORKFLOW_ENCRYPTION_KEY=kek-1:<schlüssel>` und `TRANSCRIPTION_ENCRYPTION_KEY=1:<schlüssel>` in `io3/.env` setzen (je `openssl rand -base64 32`), optional `TRANSCRIPTION_AUDIT_PSEUDONYM_KEY`. Steht schon ein Schlüssel ohne Id oder `WORKFLOW_ENCRYPTION_KEY_ID` darin, stellt `./setup.sh --migrate-keyring` um. Die Schlüssel getrennt von den Datenbanksicherungen ablegen.
2. Optional `WORKFLOW_AI_JOBS_ENABLED` und `WORKFLOW_REPORT_JOBS_ENABLED` setzen (Standard `true`).
3. `docker compose pull && docker compose up -d`.

Details, Rotation und Voraussetzungen der KI-Aufträge: [Verschlüsselung und KI-Aufträge](./verschluesselung-und-ki-auftraege.md).

### Update auf Dienste mit Upload-Grenzen

Die einstellbaren Upload-Grenzen für Inbox und Objekt-Anhänge (0 = unbegrenzt bis zur technischen Obergrenze, Standard 50 GiB) brauchen neue Versionen mehrerer Dienste. Reihenfolge: Project Service, dann Designer, dann Inbox Service und Object Storage Service, dann BFF Client Service, zuletzt die Clients. Neue Pflichtvariablen gibt es nicht. Details und die Einstellungen für einen eigenen Reverse Proxy stehen unter [Große Dateien und Upload-Grenzen](./upload-grenzen.md).

---

## 5. Logs einsehen

```bash
# Alle Services
docker compose logs -f

# Einzelner Service
docker compose logs -f io-identity-service
docker compose logs -f postgres

# Letzte N Zeilen
docker compose logs --tail=100 io-project-service
```

---

## 6. EXTERNALADDRESS

Die Variable `EXTERNALADDRESS` ist in **beiden** `.env`-Dateien (io-backend und io3) zwingend zu setzen und muss in beiden identisch sein.

- Muss der **extern erreichbare** DNS-Name oder die IP-Adresse des Hosts sein
- Muss exakt mit dem `CN` / `SAN` des TLS-Zertifikats übereinstimmen
- Wird für alle Service-Endpunkte und OAuth2-Redirects verwendet

> [!CAUTION]
> Ein falscher Wert führt zu Zertifikatswarnungen, nicht erreichbaren Services und fehlgeschlagener OAuth2-Authentifizierung.

---

## 7. Mehrere Instanzen (Multi-Instance)

Um mehrere Instanzen (z. B. Produktion + Test) auf demselben Host zu betreiben:

| Variable | Produktion | Test |
|---|---|---|
| `INSTANCE_PORT_PREFIX` | `30` | `40` |
| `DATABASE_PREFIX` | `io3` | `io3-test` |
| `S3_BUCKET_NAME_PREFIX` | `io3` | `io3-test` |
| `INSTANCE_INTERNAL_PORT_PREFIX` (nur mit mTLS) | `31` | `41` |

Alle Ports verschieben sich entsprechend dem Präfix automatisch. Mit mTLS zwischen den Diensten haben Identity, Project und BFF Client zusätzlich je einen internen Port (`x001`, `x002`, `x012`), der `INSTANCE_INTERNAL_PORT_PREFIX` folgt. Jede Instanz braucht dafür ein eigenes, freies Präfix oder eigene Ports (`IDENTITY_INTERNAL_PORT`, `PROJECT_INTERNAL_PORT`, `BFF_INTERNAL_PORT`), sonst kollidieren die internen Ports. Siehe [mTLS zwischen den Diensten](./mtls-dienste.md#2-interne-endpunkte-von-identity-project-und-bff).

---

Weitere Details zur Zertifikatskonfiguration: [https-umstellung.md](./https-umstellung.md)
Weitere Details zu Passwörtern und Secrets: [passwortverwaltung.md](./passwortverwaltung.md)
