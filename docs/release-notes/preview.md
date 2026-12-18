---
title: Preview (Unreleased)
---

# Preview (Unreleased)

_Stand: 04.12.2026_

Diese Seite sammelt alle Änderungen seit dem letzten Release (`release-3.0`) bis zum aktuellen Stand.
Beim nächsten Release wird der Inhalt in die versionierte Release-Note übernommen.

## Vor dem Update unbedingt lesen

> ⚠️ **Vor dem Update `./setup.sh --migrate-keyring` ausführen (IO3-4355):** `WORKFLOW_ENCRYPTION_KEY` und
> `TRANSCRIPTION_ENCRYPTION_KEY` sind jetzt Schlüsselringe mit Id (`kek-1:<schlüssel>`, `1:<schlüssel>`) und gehen als
> `SERVICE__ENCRYPTION__KEYRING` an Workflow Service und AI Transcription Service. Das Skript stellt eine bestehende
> `io3/.env` um, sichert sie vorher und entfernt `WORKFLOW_ENCRYPTION_KEY_ID`, `WORKFLOW_ENCRYPTION_ACTIVE_KEY_ID`,
> `TRANSCRIPTION_ENCRYPTION_ACTIVE_KEY_ID` und die `*_KEY_2`-Variablen. **Ohne Umstellung starten beide Dienste nicht.**

> ⚠️ **Breaking Change, Anmeldung kann ausfallen (IO3-4004):** BFF Client, Project Service und Identity Service
> beantworten Anfragen aus dem Browser nur noch für bekannte Herkünfte der Programme. Fehlt eine Herkunft, kann sich in
> Web-Client, Designer und Integration-Client **niemand mehr anmelden**. Die Vorlage trägt die Adressen unter
> `EXTERNALADDRESS` selbst ein. **Selbst eintragen** müssen Sie eigene Domains, Reverse Proxys, IP-Adressen und
> Kurznamen, die Edge-Sidebar sowie alle Installationen ohne diese Vorlage (eigene Compose-Dateien, Kubernetes): in `ADDITIONAL_CLIENT_ORIGINS` bzw. direkt als `SERVICE__CORS__ALLOWEDORIGINS`. Danach die
> drei Dienste neu starten, sie lesen die Liste nur beim Start. Checkliste und Beispiele (`host.docker.internal`,
> eigene Domain, Kubernetes) stehen unter „Herkünfte der Clients (CORS)“.

## Sicherheitshinweise

> ⚠️ **Sicherheitsrelevant: Schlüsselrotation (Epic IO3-4348, IO3-4355):** Die fünf Schlüssel der Datenbank-Verschlüsselung
> (`ENCRYPTION_KEY`, `VAULT_ENCRYPTION_KEY`, `IDENTITY_ENCRYPTION_KEY`, `WORKFLOW_ENCRYPTION_KEY`, `TRANSCRIPTION_ENCRYPTION_KEY`)
> sind Schlüsselringe `k2:<neu>,k1:<alt>`: der erste Eintrag verschlüsselt, die übrigen entschlüsseln nur noch. Nach dem Start
> verschlüsseln die Dienste alles neu, was an einem alten Schlüssel hängt, und melden im Log, wann er entfernt werden darf.
> `ENCRYPTION_KEY`, `VAULT_ENCRYPTION_KEY` und `IDENTITY_ENCRYPTION_KEY` funktionieren als einzelner Schlüssel ohne Id
> unverändert weiter. Neue Installationen bekommen von `setup.sh` Einträge mit Id. Ablauf: [Schlüssel rotieren](../administration/schluesselrotation.md).

> ⚠️ **Sicherheitsrelevant:** Der Identity Service prüft Anmelde-Rücksprungadressen. Die Vorlage trägt die Adressen von Designer, Web-Client, Integration-Client und Desktop ein, unbekannte Adressen werden standardmäßig abgelehnt (`REDIRECT_URI_CHECK=enforce`). Zusätzliche Adressen, etwa die der Edge-Sidebar, gehören in `ADDITIONAL_REDIRECT_URIS` (IO3-2571). (#2)

> ⚠️ **Sicherheitsrelevant:** Qdrant, Weaviate und Solr sind nur noch mit Zugangsdaten erreichbar (`QDRANT_API_KEY`, `WEAVIATE_API_KEY`, `SOLR_USER`/`SOLR_PASS`/`SOLR_TOKEN`), anonymer Zugriff auf Weaviate ist abgeschaltet.

> ⚠️ **Sicherheitsrelevant:** `.env`-Dateien werden nicht mehr im Repository geführt. Als Vorlage dienen `io-backend/.env.example` und `io3/.env.example`, damit Kennwörter und Schlüssel nicht versehentlich eingecheckt werden.

> ⚠️ **Sicherheitsrelevant:** Dienste rufen Module nur noch mit einem eigenen Modul-Secret auf (`MODULE_SHARED_SECRET`, neue Pflichtvariable in `io3/.env`). Es ist nicht das Plattform-Secret `SHARED_SECRET` und darf ihm nicht gleichen. Ohne Wert schlagen alle Modulaufrufe fehl. Beim Update erst die Variable setzen, dann die Dienste, dann die Module aktualisieren (IO3-3486, IO3-3483).

> ⚠️ **Sicherheitsrelevant:** Der Workflow Service verschlüsselt die Daten sensibler Workflows mit einem eigenen Hauptschlüssel (`WORKFLOW_ENCRYPTION_KEY`, neue Pflichtvariable in `io3/.env`, IO3-3797), der AI Transcription Service Aufträge mit der Richtlinie `local` mit `TRANSCRIPTION_ENCRYPTION_KEY` (Pflicht). Beide Dienste starten ohne gültigen Schlüssel nicht. Die Schlüssel nie ändern, nur rotieren, und getrennt von den Datenbanksicherungen aufbewahren.

> ⚠️ **Sicherheitsrelevant:** Das Einrichtungsskript `setup.sh` schlägt zufällige Kennwörter und Schlüssel vor und schreibt sie zusätzlich im Klartext in `INSTALLATIONSNACHWEIS.md`. Diese Datei nach dem sicheren Ablegen der Werte löschen.

> ⚠️ **Sicherheitsrelevant:** BFF Client, Project Service und Identity Service beantworten Anfragen aus dem Browser nur noch für die Herkünfte der eigenen Clients (IO3-4004). Die Vorlage leitet sie aus `INSTANCE_HTTP_TYPE`, `EXTERNALADDRESS` und den Client-Ports ab und setzt sie als `SERVICE__CORS__ALLOWEDORIGINS` sowie als SSO-Herkünfte. Eigene Kunden-Domains und die Edge-Sidebar gehören in die neue Variable `ADDITIONAL_CLIENT_ORIGINS`. Beim Update erst diese Vorlage, dann die drei Dienste aktualisieren, siehe „Herkünfte der Clients (CORS)“ (IO3-4011).

## Features

- Docker-Umgebung für ACTIWARE.IO 3 in zwei getrennten Stacks: `io-backend` für die Infrastruktur (PostgreSQL 18, Redis 8, Solr 9, S3, Qdrant, Weaviate) und `io3` für alle Services, Clients und Module
- Modul-Abhängigkeiten zur Laufzeit (IO3-4157): neuer Schalter `MODULE_DEPENDENCY_ENABLED` (`SERVICE__MODULEDEPENDENCY__ENABLED`) am SDK Service, standardmäßig aus. Der SDK Service erhält über `*projectEnv` den Endpunkt des Project Service, den er für die Freigaben braucht. Beschrieben unter „Modul-Abhängigkeiten zur Laufzeit“
- Interaktives Einrichtungsskript `setup.sh`, das die Eckdaten abfragt und beide `.env`-Dateien erzeugt
- Anmelde-Adressen für die Redirect-Prüfung des Identity Service, mit eigener Doku-Seite „Anmelde-Adressen“ **[Sicherheit]** (#2)
- Vektorspeicher Weaviate mit Reranker, standardmäßig mit dem mehrsprachigen Modell `baai-bge-reranker-v2-m3`
- Notification Service mit E-Mail-Versand über Microsoft Graph, inklusive Absenderprofil und Empfänger für Sperrberichte
- Lookup Service und Integration Flow Service als neue Services
- AI Transcription Service als neuer Service (Port `…021`), inklusive Image-Variable `VERSION_IO_SERVICE_AI_TRANSCRIPTION`
- Skill Runner als optionaler Ausführungs-Container für die Skripte von Agent-Skills (IO3-3075): vollständig, aber auskommentiert in `io3/services.docker-compose.yml` (Runner, Sidecar für die Netzsperre, internes Netz `skill_runner_net`, Volume), dazu die vorbereiteten Zeilen am `io-ai-chat-service`, die Variablen `SKILL_RUNNER_SHARED_SECRET`, `SKILL_RUNNER_MEM_LIMIT`, `SKILL_RUNNER_CPUS` und `VERSION_IO_SKILL_RUNNER` in `io3/.env.example` sowie die Anleitung „Skill Runner einschalten“. Der Runner wird nicht am Host veröffentlicht.
- Integration Flow Service erhält die Endpunkte von Data Flow, Object Storage, OCR, Workflow, Inbox und Docs Service, Worker Queue Service die Endpunkte von Integration Flow, Workflow und Inbox Service (integrierte Prozessoren)
- Integration-Client als eigener Client (Port `…203`), inklusive SSO-Freigabe im Identity Service
- Integration-Client in andere Web-Anwendungen einbetten: neue Variable `FRAME_ANCESTORS` in `io3/.env` mit den Adressen der einbettenden Anwendungen, getrennt durch Leerzeichen. Leer bleibt das Einbetten gesperrt
- Modul-Secret `MODULE_SHARED_SECRET` (IO3-3486, IO3-3483): neuer Anker `x-moduleGrpcEnv` (`SERVICE__MODULEGRPC__SHAREDSECRET`) an Project, Worker Queue, Workflow, Inbox, AI RAG, AI Chat, Client Service, Data Flow, Integration Flow und Lookup sowie an allen Modulen in `io3/modules.docker-compose.yml`. Der SDK Service bekommt ihn nicht, er ruft keine Module mehr auf. `setup.sh` erzeugt den Wert (64 Zeichen HEX) und prüft, dass er nur ASCII enthält und nicht gleich `SHARED_SECRET` ist **[Sicherheit]**
- Modul-Secret für den Vault (IO3-4280): Der Vault ruft Module für den Test von Zugangsdaten je Benutzer auf (Speichern durch den Anwender, Verbindungstest im Designer) und bekommt dafür das Modul-Secret (`*moduleGrpcEnv`, `SERVICE__MODULEGRPC__SHAREDSECRET`). Ohne Wert scheitert jeder dieser Tests (`USER_CREDENTIAL_TEST_UNAVAILABLE`)
- Eigener Schlüssel `VAULT_ENCRYPTION_KEY` für die gespeicherten Zugangsdaten des Vault Service, getrennt vom `ENCRYPTION_KEY` der übrigen Services; `setup.sh` erzeugt ihn für neue Installationen **[Sicherheit]**
- Verschlüsselung sensibler Workflows (IO3-3797): Der Workflow Service bekommt den Schlüsselring `SERVICE__ENCRYPTION__KEYS__0__ID`/`__VALUE` und `SERVICE__ENCRYPTION__ACTIVEKEYID` aus `WORKFLOW_ENCRYPTION_KEY`, `WORKFLOW_ENCRYPTION_KEY_ID` (Standard `kek-1`) und `WORKFLOW_ENCRYPTION_ACTIVE_KEY_ID`. Vorbereitete, auskommentierte Zeilen für einen zweiten Schlüssel bei der Rotation. `setup.sh` erzeugt den Schlüssel (Base64, 32 Byte) und prüft Format und Abstand zu `SHARED_SECRET` **[Sicherheit]**
- AI Transcription Service: Hauptschlüssel `SERVICE__ENCRYPTION__MASTERKEYS__1` aus `TRANSCRIPTION_ENCRYPTION_KEY` (Pflicht), `SERVICE__ENCRYPTION__ACTIVEKEYID` aus `TRANSCRIPTION_ENCRYPTION_ACTIVE_KEY_ID` (Standard `1`) und Pseudonym-Schlüssel des Audits `SERVICE__AUDIT__PSEUDONYMKEY` aus `TRANSCRIPTION_AUDIT_PSEUDONYM_KEY` (optional); `setup.sh` erzeugt beide Schlüssel **[Sicherheit]**
- KI- und Berichts-Aufträge des Workflow Service (Epic IO3-3779): `SERVICE__AIJOBS__ENABLED` und `SERVICE__REPORTJOBS__ENABLED` über `WORKFLOW_AI_JOBS_ENABLED` und `WORKFLOW_REPORT_JOBS_ENABLED`, in der Vorlage eingeschaltet. Der Workflow Service erhält dafür die Endpunkte von AiChat (`SERVICE__ENDPOINTS__AICHATSERVICE__*`) und AI Agent Functions (`x-aiAgentFunctionsEnv`); die übrigen Stellschrauben stehen auskommentiert mit ihren Standardwerten in der Compose-Datei
- Neue Seite „Verschlüsselung und KI-Aufträge“: Schlüssel, Rotation in zwei Schritten, Sicherung, Voraussetzungen und Fehlercodes der KI-Aufträge, Update einer bestehenden Installation
- Installationsschlüssel des Identity Service `IDENTITY_ENCRYPTION_KEY` (IO3-3489) als `SERVICE__SECURITY__IDENTITYENCRYPTIONKEY`, Pflicht und ohne Rückfall auf `ENCRYPTION_KEY`. Der Identity Service schützt damit seine gespeicherten Secrets und Signaturschlüssel und startet ohne ihn nicht; `setup.sh` erzeugt ihn für neue Installationen (64 Zeichen HEX) **[Sicherheit]**

## Improvements

- Release-Images (`3.x.y`, `3-latest`) kommen aus der privaten Registry `hub.actiware.de/actiware-io` statt von Docker Hub. Dafür ist ein `docker login hub.actiware.de` mit Zugangsdaten nötig, die ACTIWARE an Partner vergibt, siehe README, Abschnitt „Anmelden an der Registry“. Bestehende `.env`-Dateien mit `actiwareio/...` müssen angepasst werden (IO3-3996, IO3-4256)

- Der Project Service kennt den Document Viewer Service und kann dessen Einstellungen aktualisieren
- S3-Speicher wechselt von MinIO auf Silo (`pgsty/silo`)
- Container-Images sind über vollständige Image-Angaben konfigurierbar (z.B. `VERSION_IO_SERVICE_IDENTITY=hub.actiware.de/actiware-io/io-identity-service:3-latest`), Standard ist jeweils `3-latest`
- Einheitliche Namen für Docker-Volumes (`postgres-data`, `qdrant-data`, `s3-data`, `weaviate-data`, `redis-data`, `solr-data`)
- Zertifikate, CA-Zertifikat, Kerberos-Keytab und Importverzeichnis liegen unter festen Pfaden auf dem Host (`/aw/certs`, `/aw/CAs`, `/aw/kerberos`, `/aw/imports`) und sind über `CERT_DIR`, `CA_DIR`, `KERBEROS_KEYTAB_DIR` und `IMPORTS_DIR` anpassbar
- Healthcheck für Weaviate, Redis speichert seine Daten in einem eigenen Volume
- Standardsprache der Container ist `de_DE.UTF-8`
- Administratoren-Dokumentation überarbeitet und erweitert (Einrichtung, HTTPS-Umstellung, Passwortverwaltung) und in den zentralen Dokumentationsdienst übernommen
- Neue Seite „Große Dateien und Upload-Grenzen“ (IO3-3635): Grenzen für Inbox und Objekt-Anhänge im Designer (0 = unbegrenzt), technische Obergrenze je Datei über `SERVICE__UPLOAD__MAXFILESIZEBYTES` (Standard 50 GiB), `SERVICE__UPLOAD__PARTSIZEMEGABYTES` und `SERVICE__UPLOAD__MAXCONCURRENCY` an Inbox und Object Storage, Einstellungen für einen eigenen Reverse Proxy (nginx, ingress-nginx, Traefik, Caddy, IIS/ARR) und Reihenfolge beim Update. Die Vorlage selbst hat keinen Reverse Proxy, die Compose-Dateien bleiben unverändert

## Bugfixes

- Anmeldung: Die SSO-Herkünfte des Identity Service enthalten jetzt seine eigene Herkunft (`…:30001`). Bisher meldete das Log bei jeder Anmeldung `CORS policy execution failed` für `https://<EXTERNALADDRESS>:30001`, weil die Anmeldeseite ihr Formular an den Identity Service zurückschickt (IO3-4011)
- Modul-Oberflächen im Client (Bereiche, Seitenleiste, Tabs): Der BFF Client erhält den Modul-Proxy. Die Herkünfte von Web-Client und Integration-Client stehen immer in `MODULEPROXY__ALLOWEDHOSTORIGINS`, dazu `SERVICE__ENDPOINTS__CLIENTSERVICE__SHAREDSECRET`. Bisher scheiterte jede Modul-Oberfläche schon am CORS-Preflight der Ticket-Route („Request origin … does not have permission to access the resource“). Eingeschaltet wird der Proxy über die neue Variable `MODULE_ORIGIN_TEMPLATE` (Wildcard-DNS und -Zertifikat für `*.modules.<EXTERNALADDRESS>`), weitere Herkünfte wie die Edge-Sidebar über `MODULE_PROXY_EXTRA_HOST_ORIGIN`. Beschrieben unter „Modul-Oberflächen im Client“ (IO3-4015)
- Dienst-Einstellungen (Designer > Maintenance > Services): Alle Services mit Einstellungsseite erhalten den Endpunkt des Project Service (`x-projectEnv`, `SERVICE__ENDPOINTS__PROJECTSERVICE__*`). Bisher holte kein Service seine Einstellungen ab und meldete keinen Ausgangsstand, Felder ohne Standardwert blieben im Designer leer. Der Project Service erhält zusätzlich den Endpunkt des BFF Client (`x-bffClientEnv`), und die Vorlage legt den BFF nicht mehr auf `Http1` fest: Der BFF bietet HTTP/2 selbst an (`Kestrel:EndpointDefaults:Protocols`, IO3-3233), gespeicherte Einstellungen kommen dort sofort per Push an statt erst mit dem nächsten Abruf
- Anmeldung mit eigenen Zugangsdaten (OpenID je Benutzer, MCP-Anmeldung): Der BFF Client erhält die Rückkehrseite des Web-Clients (`USERCREDENTIALS__OAUTH__CLIENTRETURNURL`), der Vault den MCP-Callback des BFF (`SERVICE__USERCREDENTIALS__MCPCALLBACKURL`) und die Testseite des Designers (`SERVICE__USERCREDENTIALS__TESTLOGINREDIRECTURIS__0`). Bisher endete die Anmeldung mit `LOGIN_RETURN_NOT_CONFIGURED` bzw. `CALLBACK_NOT_CONFIGURED`. Beschrieben unter „Anmelde-Adressen“ (IO3-3180)
- Inbox Service: Die Archivierung über einen Prozess (`StartArchiveProcess`) bricht nicht mehr mit „Integration flow service URL is not configured“ ab, weil der Service jetzt den Endpunkt des Integration Flow Service erhält
- Workflow Service: Die Regel-Aktion „Prozess starten“ bricht nicht mehr mit „Service:Endpoints:IntegrationFlowService:Url is not configured“ ab, weil der Service jetzt den Endpunkt des Integration Flow Service erhält (`x-integrationFlowEnv`, IO3-3583)
- Client Service erhält den Endpunkt des Integration Flow Service (`x-integrationFlowEnv`), der Workflow Service den Endpunkt des Docs Service (`x-docsEnv`); bisher fehlte der Anker (IO3-3604). Der OCR Service bekommt ihn bewusst nicht: Der Integration Flow Service holt OCR-Ergebnisse synchron und nimmt keine OCR-Rückmeldung entgegen
- Docs Service: Verknüpfungen zu Business-Objekten und Workflows werden nicht mehr als defekt gemeldet, weil die Endpunkte von Object Storage und Workflow Service gesetzt sind (#1)
- Document Viewer Service: Der Project Service verwendet das gemeinsame Secret (`SHARED_SECRET`) statt des Client-Secrets
- Identity Service erhält seine eigene Endpunkt-Konfiguration, die SSO-Freigaben umfassen nun auch Integration-Client und Anmelde-Callback
- Vault Service: `SERVICE__SECURITY__SHAREDSECRET` erhält in `x-secureEnv` den `ENCRYPTION_KEY` statt des `SHARED_SECRET`. Mit dem `SHARED_SECRET` scheiterten Publish und Test-Publish mit `ERROR_SHARED_DECRYPTION_FAILED`, weil der Vault die Sicherheitsdaten des Project Service nicht entschlüsseln konnte
- Vault-Schlüssel: `SERVICE__SECURITY__ENCRYPTIONKEY` wird jetzt einheitlich im gemeinsamen Sicherheitsblock von Services und Modulen gesetzt (`VAULT_ENCRYPTION_KEY`, leer: `ENCRYPTION_KEY`), statt nur am Vault Service **[Sicherheit]**
- Services mit Qdrant-Anbindung erhalten den `QDRANT_API_KEY` über `SERVICE__ENDPOINTS__VECTORSTORE__QDRANT__APIKEY` und erreichen den abgesicherten Qdrant **[Sicherheit]**
- `io3/.env.example`: Die Hinweiszeile zu `CLIENT_ID`/`CLIENT_SECRET` war nicht als Kommentar markiert und machte die erzeugte `.env` ungültig
- Log-Level-Einstellungen greifen wieder: SQL-Befehle erscheinen nicht mehr auf Stufe `Information`
- Importverzeichnis wird für Core-Modul und Output Manager mit geteilter Mount-Propagation eingebunden, nachträglich eingehängte Laufwerke sind damit im Container sichtbar
- Solr-Healthcheck nutzt die Zugangsdaten und den tatsächlich angelegten Core (`SOL_BASE_INDEXNAME`)

## Migrationshinweise

Dieses Preview ersetzt die Docker-Umgebung von ACTIWARE.IO 3 vollständig. Ein Update einer bestehenden 3.0-Installation in place ist nicht vorgesehen.

- **Neue Verzeichnisstruktur:** Die Compose-Dateien im Wurzelverzeichnis (`docker-compose.yml`, `backend.docker-compose.yml`, `services.docker-compose.yml`, `module.docker-compose.yml`) und die Apache-Proxy-Konfiguration entfallen. Gestartet wird zuerst `io-backend`, danach `io3`.
- **Infrastruktur:** RabbitMQ und MinIO entfallen, neu sind Redis, Silo (S3), Qdrant und Weaviate. PostgreSQL läuft standardmäßig in Version 18.
- **Konfiguration:** `.env` aus `.env.example` erzeugen, am einfachsten mit `./setup.sh`. Die Versionsvariablen heißen jetzt `VERSION_*` statt `VERSION_TAG_*` und enthalten die vollständige Image-Angabe.
- **Volumes:** Wer einen frühen Stand dieser Umgebung betreibt, findet Daten aus `postgre-data`, `qdrant-storage`, `weaviate_data` und `./data/s3` nicht automatisch in den neu benannten Volumes wieder. Daten vor dem Umstieg sichern und übernehmen.
- **Pfade:** Zertifikate, CA, Kerberos-Keytab und Importe werden standardmäßig unter `/aw/…` auf dem Host erwartet statt relativ zum Repository.
- **Kerberos-Keytab:** Die Keytab wird jetzt im Designer hochgeladen (Wartung → Identity Service → Kerberos) und vom Identity Service nach `KERBEROS_KEYTAB_DIR` geschrieben. Das Verzeichnis braucht dafür Schreibrecht für den Container; eine schreibgeschützt eingehängte Keytab zeigt der Designer nur an. Siehe README, Abschnitt 2.1.
- **IO2:** Der Identity Service bindet IO2 nicht mehr an; `SERVICE__LEGACY__*`-Variablen werden ignoriert. Die alte Datenbank des Authentication Service kann der Administrator löschen, sobald kein IO2 mehr darauf zugreift.
- **Anmeldung:** Ab Identity Service 3.0.9 schlägt die Anmeldung mit `Invalid redirect_uri` fehl, wenn eine Client-Adresse fehlt. Zusätzliche Adressen in `ADDITIONAL_REDIRECT_URIS` eintragen, siehe „Anmelde-Adressen“.
- **Logging:** Die Serilog-Variablen heißen `SERILOG__…` statt `SERVICE__SERILOG__…`. Eigene Overrides entsprechend umbenennen.
- **Modul-Secret:** Reihenfolge beim Update: erst `MODULE_SHARED_SECRET` in `io3/.env` setzen, dann die Dienste, dann die Module aktualisieren (siehe Administratoren-Dokumentation, „Update auf Dienste mit Modul-Secret“). Ohne Wert schlagen alle Modulaufrufe mit `MODULE_SECRET_MISSING` fehl. Kundenmodule und Module aus eigenen Override-Dateien brauchen `SERVICE__MODULEGRPC__SHAREDSECRET: "${MODULE_SHARED_SECRET}"` ebenfalls. Kundenmodule, die bisher das Plattform-Secret prüfen, müssen auf das Modul-Secret umgestellt werden. Eine Änderung des Werts verlangt einen Neustart von Diensten und Modulen.
- **Modul-Secret am Vault:** Bestehende `.env` braucht keine Änderung, `MODULE_SHARED_SECRET` ist schon Pflicht. Nach dem Update den Vault neu starten (`docker compose up -d io-vault-service`). Installationen ohne diese Vorlage setzen am Vault `SERVICE__MODULEGRPC__SHAREDSECRET` von Hand, mit demselben Wert wie Project Service und Module.
- **Identity-Schlüssel:** Bestehende Installationen tragen `IDENTITY_ENCRYPTION_KEY` (nicht leer, keine Mindestlänge; empfohlen ist ein langer, zufälliger Wert, z. B. `openssl rand -hex 32`) vor dem ersten Start des neuen Identity Service in `io3/.env` ein, sonst startet er nicht. Lief er schon ohne eigenen Schlüssel, hat er den `ENCRYPTION_KEY` verwendet; dann diesen Wert eintragen. Danach nicht mehr ändern.
- **Vault-Schlüssel:** Bestehende Installationen lassen `VAULT_ENCRYPTION_KEY` leer, der Vault verwendet dann weiter den `ENCRYPTION_KEY`. Seine gespeicherten Zugangsdaten sind mit diesem Schlüssel verschlüsselt; ein neuer Wert machte sie unlesbar.
- **Verschlüsselung sensibler Workflows und AI Transcription:** Vor dem Update `WORKFLOW_ENCRYPTION_KEY=kek-1:<schlüssel>` und `TRANSCRIPTION_ENCRYPTION_KEY=1:<schlüssel>` in `io3/.env` setzen (je `openssl rand -base64 32`, Format seit IO3-4355; ältere Einträge stellt `./setup.sh --migrate-keyring` um). Ohne gültigen Schlüssel starten Workflow Service und AI Transcription Service nicht. Wer die KI-Aufträge noch nicht nutzen will, setzt `WORKFLOW_AI_JOBS_ENABLED=false`. Siehe „Verschlüsselung und KI-Aufträge“.
- **Modul-Abhängigkeiten:** Bestehende `.env`-Dateien brauchen keine Änderung, ohne die Zeile `MODULE_DEPENDENCY_ENABLED` bleibt die Laufzeit aus. Vor dem Einschalten alle Dienste auf einen Stand mit Modul-Abhängigkeiten bringen. Die Migration des SDK Service leert beim Ausrollen die Modul-Konfiguration (`module_config`), deshalb jedes Projekt in jeder Solution neu veröffentlichen, bevor Sie den Schalter setzen. Siehe „Modul-Abhängigkeiten zur Laufzeit“.
