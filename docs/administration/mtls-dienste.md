---
title: mTLS zwischen den Diensten
---

# mTLS zwischen den Diensten

Die io3-Dienste weisen sich untereinander standardmäßig mit einem gemeinsamen Shared Secret aus. Alternativ zeigt jeder Dienst ein eigenes Client-Zertifikat vor (mTLS). Der empfangende Dienst erkennt den Aufrufer dann am Zertifikat, und ein abgegriffenes Secret genügt nicht mehr.

> **Voraussetzung:** Alle Dienste laufen mit Images, die mTLS unterstützen. Laufen noch ältere Images, nur **`Both`** verwenden.
>
> Die Module (`io-module-*`) haben kein Dienstzertifikat. Ihr einziger Aufruf bei den Diensten ist das Hochladen des Modulpakets an den Project Service beim Start. Dafür senden sie mit `mtls.docker-compose.yml` das Modul-Secret (`MODULE_SHARED_SECRET`), das Project auf dieser Route auch im Modus `ClientCertificate` annimmt. Die Kanäle zwischen Diensten und Modulen nutzen ohnehin das Modul-Secret. Das Plattform-Secret bekommen die Module in dieser Variante nicht.

---

## 1. Modi

| `SERVICE_AUTH_MODE` | Dienste nehmen an | Wofür |
|---|---|---|
| `SharedSecret` | nur das Shared Secret | Standard |
| `Both` | Shared Secret oder Dienstzertifikat | Umstellung: erst alle Dienste mit Zertifikat ausstatten |
| `ClientCertificate` | nur ein Dienstzertifikat | Zielzustand, sobald alle Dienste ein Zertifikat vorzeigen |

Im Modus `ClientCertificate` fordert der Dienst beim Verbindungsaufbau ein Zertifikat an, verlangt es aber nicht. Die Verbindung kommt also auch ohne Zertifikat zustande. Ein Dienstaufruf ohne gültiges Dienstzertifikat bekommt dann `401` (gRPC: `Unauthenticated`). Anonyme Health-Endpunkte bleiben ohne Zertifikat erreichbar, Health-Checks und Monitoring brauchen also kein Zertifikat.

Ein Dienstzertifikat gilt nur, wenn
- es von einer der eingetragenen ausstellenden CAs stammt (`SERVICE_AUTH_CA_CRT`). Ist das eine Unter-CA, genügt sie allein; die übergeordnete Root gehört nicht in die Datei und wird nicht vertraut, sonst würden z. B. die Zertifikate anderer Unter-CAs derselben Root mitgelten.
- es die Verwendung **Client-Authentifizierung** (EKU clientAuth) erlaubt.
- es den Dienstnamen als URI im SAN trägt: `io3://service/<Dienstname>`.
- es gültig und nicht gesperrt ist (`SERVICE_AUTH_REVOKED`).

### Dienstnamen

| Container | Dienstname |
|---|---|
| `io-vault-service` | `VaultService` |
| `io-identity-service` | `IdentityService` |
| `io-project-service` | `ProjectService` |
| `io-integration-flow-service` | `IntegrationFlowService` |
| `io-worker-queue-service` | `WorkerQueueService` |
| `io-ai-chat-service` | `AiChatService` |
| `io-workflow-service` | `WorkflowService` |
| `io-data-flow-service` | `DataFlowService` |
| `io-object-storage-service` | `ObjectStorageService` |
| `io-client-service` | `ClientService` |
| `io-bff-client-service` | `BffClientService` |
| `io-document-viewer-service` | `DocumentViewerService` |
| `io-ai-rag-service` | `AiRagService` |
| `io-inbox-service` | `InboxService` |
| `io-sdk-service` | `SdkService` |
| `io-ai-agent-functions-service` | `AiAgentFunctionsService` |
| `io-notification-service` | `NotificationService` |
| `io-docs-service` | `DocsService` |
| `io-lookup-service` | `LookupService` |
| `io-ocr-service` | `OcrService` |
| `io-ai-transcription-service` | `AiTranscriptionService` |

---

## 2. Interne Endpunkte von Identity, Project und BFF

Identity, Project und BFF bedienen Browser. Ihr öffentlicher Port fordert deshalb nie ein Client-Zertifikat an, sonst würde der Browser nach einem Zertifikat fragen. Für Dienstaufrufe bekommen die drei mit `mtls.docker-compose.yml` einen zweiten Endpunkt `Internal` (Container-Port 8443, gleiches Serverzertifikat wie der öffentliche Port):

| Dienst | öffentlich | intern | Dienstaufrufe über den internen Port |
|---|---|---|---|
| Identity | 30001 | 31001 | gRPC-Verwaltung (Berechtigungen registrieren, Lookup, Benutzer und Gruppen) |
| Project | 30002 | 31002 | Einstellungen holen (alle Dienste) und weitere Dienst-Routen |
| BFF Client | 30012 | 31012 | Einstellungen empfangen (Push vom Project Service) |

Die Ports folgen `INSTANCE_INTERNAL_PORT_PREFIX` (Vorgabe `31`). Bei mehreren Instanzen auf einem Host jeder Instanz ein eigenes Präfix geben, z. B. `41` neben `INSTANCE_PORT_PREFIX=40`.

Wer die Ports selbst vergeben will, setzt sie einzeln in `io3/.env`:

| Variable | Vorgabe |
|---|---|
| `IDENTITY_INTERNAL_PORT` | `<INSTANCE_INTERNAL_PORT_PREFIX>001` |
| `PROJECT_INTERNAL_PORT` | `<INSTANCE_INTERNAL_PORT_PREFIX>002` |
| `BFF_INTERNAL_PORT` | `<INSTANCE_INTERNAL_PORT_PREFIX>012` |

Ein gesetzter Port gilt überall: als veröffentlichter Port und in den Adressen, die die anderen Dienste aufrufen. Die Ports müssen auf dem Host frei sein und sich zwischen Instanzen unterscheiden. Die Tabellen in diesem Abschnitt zeigen die Vorgaben.

Browser brauchen die internen Ports nicht; eine Firewall kann sie auf die Docker-Hosts beschränken.

Der Modus (`SERVICE_AUTH_MODE`) gilt bei den dreien nur auf dem internen Endpunkt. Im Modus `ClientCertificate` sind ihre Dienst-Routen nur noch dort erreichbar, auf dem öffentlichen Port antworten sie mit `404`. In `Both` bleiben sie dort zusätzlich mit dem Shared Secret erreichbar, damit noch nicht umgestellte Aufrufer weiterlaufen. Die Dienste zeigen in `mtls.docker-compose.yml` auf die internen Ports:

| Variable | Bei | Wert |
|---|---|---|
| `SERVICE__ENDPOINTS__IDENTITYSERVICE__GRPCURL` | allen Diensten | `https://<EXTERNALADDRESS>:31001` |
| `SERVICE__ENDPOINTS__IDENTITYSERVICE__URL` | allen Diensten außer Identity, Project und BFF | `https://<EXTERNALADDRESS>:31001` |
| `SERVICE__SERVER_AUTH__IDENTITY_SERVICE_GRPC` | Identity | `https://<EXTERNALADDRESS>:31001` |
| `SERVICE__ENDPOINTS__PROJECTSERVICE__URL` | allen Diensten außer Project | `https://<EXTERNALADDRESS>:31002` |
| `SERVICE__ENDPOINTS__BFFCLIENTSERVICE__URL` | Project | `https://<EXTERNALADDRESS>:31012` |

Project und BFF behalten die öffentliche Identity-URL, weil sie Browser zur Anmeldung dorthin schicken; ihre Dienstaufrufe an Identity laufen über `GRPCURL`. Die anderen Dienste rufen Identity (Delegation, Einstellungen, Verwaltung) über den internen Port; die Schlüssel für die Token-Prüfung (JWKS) sind dort ebenfalls anonym abrufbar. Die Clients (Designer, Web-Client, Integration-Client) und die Module nutzen weiter die öffentlichen Ports.

mTLS setzt https zwischen den Diensten voraus (`INSTANCE_HTTP_TYPE=https`).

---

## 3. Zertifikate bereitstellen

Woher die Zertifikate kommen, entscheidet die Installation. Das Skript im Hauptverzeichnis erzeugt sie in beiden Fällen, ohne Angabe für alle Dienste:

**Mit einer vorhandenen CA** (z. B. einer Unter-CA aus AD CS oder einer eigenen PKI):

```bash
sudo ./create-service-certificates.sh --ca-cert /pfad/unter-ca.crt --ca-key /pfad/unter-ca.key
```

Danach in `io3/.env` `SERVICE_AUTH_CA_CRT=/pfad/unter-ca.crt` setzen, nur die Unter-CA, ohne ihre Root.

**Ohne eigene PKI**: Das Skript legt eine eigene Dienst-CA an (`/aw/CAs/service-ca.crt` und `.key`) und nutzt sie bei jedem weiteren Aufruf wieder:

```bash
sudo ./create-service-certificates.sh
```

Das Skript legt pro Dienst ein Verzeichnis `/aw/certs/services/<Dienstname>/` mit `service.crt` und `service.key` an. Jeder Dienst bekommt nur sein eigenes Verzeichnis eingehängt, als Ganzes: Nur so sieht er erneuerte Dateien ohne Neustart. Die Laufzeit ist 90 Tage, mit `--days` einstellbar. Einzelne Dienste: Namen anhängen, z. B. `./create-service-certificates.sh IntegrationFlowService`. Am Ende zeigt es die Seriennummern. Mit `sudo` gehören die Schlüssel der Gruppe 3000, unter der die Container lesen. Der Schlüssel der CA wird nie in einen Container gemountet. `--help` zeigt alle Optionen und Dienstnamen.

Wer die Zertifikate selbst ausstellt (z. B. aus einer AD-CS-Vorlage), braucht dieselben Merkmale: EKU clientAuth, URI-SAN `io3://service/<Dienstname>`, PEM-Dateien `service.crt` und `service.key` im Verzeichnis des Dienstes. Beim Austausch die neuen Dateien erst im selben Verzeichnis ablegen und dann umbenennen, damit der Dienst nie eine halbe Datei liest.

---

## 4. Umstellen

Diese Schritte gelten für die mitgelieferten Compose-Dateien. Für eine eigene Bereitstellung siehe [Abschnitt 6](#6-eigene-bereitstellung-ohne-die-mitgelieferten-compose-dateien).

**Vorher prüfen:**

- Zwischen den Diensten läuft https (`INSTANCE_HTTP_TYPE=https`).
- Das Serverzertifikat passt zu `EXTERNALADDRESS`. Es gilt auch für die internen Ports von Identity, Project und BFF.
- Die internen Ports (Vorgabe 31001, 31002, 31012) sind von allen Docker-Hosts aus erreichbar. Eine Firewall zwischen den Hosts muss sie durchlassen.
- `MODULE_SHARED_SECRET` ist gesetzt. Die Module laden ihr Paket damit beim Project Service hoch.
- Eigene Einstellungen in einer `docker-compose.override.yml` oder anderen Zusatzdateien überschreiben keine Adressen der Dienste untereinander (`SERVICE__ENDPOINTS__*`). Sonst zeigen diese Dienste weiter auf die öffentlichen Ports und bekommen im Modus `ClientCertificate` `404`.

**Schritte:**

1. **Images:** Alle Dienste auf Images mit mTLS-Unterstützung bringen und wie gewohnt starten.
2. **Zertifikate:** `sudo ./create-service-certificates.sh` (siehe oben).
3. **`Both` einschalten**, in `io3/.env`:

   ```bash
   COMPOSE_FILE=docker-compose.yml:mtls.docker-compose.yml
   SERVICE_AUTH_MODE=Both
   ```

   Mit gesetztem `COMPOSE_FILE` lädt Docker Compose eine vorhandene `docker-compose.override.yml` nicht mehr von selbst. Gibt es eine, gehört sie mit in die Liste, sonst fallen ihre Einstellungen ohne Meldung weg:

   ```bash
   COMPOSE_FILE=docker-compose.yml:docker-compose.override.yml:mtls.docker-compose.yml
   ```

   ```bash
   cd io3 && docker compose up -d
   ```

   Danach prüfen: Anmeldung, Veröffentlichen, Einstellungen unter Maintenance > Services, ein Integration Flow mit Vault-Knoten. Im Log des empfangenden Dienstes erscheint ein Aufrufer mit Zertifikat als `service:<Dienstname>`.
4. **`ClientCertificate` einschalten**, erst wenn in `Both` alles läuft:

   ```bash
   SERVICE_AUTH_MODE=ClientCertificate
   ```

   ```bash
   cd io3 && docker compose up -d
   ```

**Shared Secret:** `SHARED_SECRET` bleibt in `io3/.env` gesetzt. Die Dienste senden es weiter mit, es schadet nicht: Im Modus `ClientCertificate` entscheidet allein das Zertifikat, ein Secret ohne Zertifikat wird abgelehnt. Die Module brauchen es nicht für den Project Service (Upload mit dem Modul-Secret, siehe oben).

**Zurück:** `SERVICE_AUTH_MODE=SharedSecret` setzen oder `mtls.docker-compose.yml` wieder aus `COMPOSE_FILE` nehmen, danach `docker compose up -d`.

---

## 5. Erneuern und sperren

- **Erneuern:** Das Skript erneut ausführen, mit derselben CA, auch für einzelne Dienste (`./create-service-certificates.sh ProjectService`). Die Dienste lesen die neuen Dateien ohne Neustart, nach wenigen Sekunden. Neue Verbindungen nutzen das neue Zertifikat sofort. Bereits offene Verbindungen behalten das alte, bis sie neu aufgebaut werden. Deshalb rechtzeitig vor Ablauf erneuern.
- **Ablauf:** Jeder Dienst prüft sein eigenes Dienstzertifikat und die Dienst-CAs beim Start und danach täglich. Ab 30 Tagen Restlaufzeit (`SERVICE__SERVICE_AUTH__EXPIRY_WARNING_DAYS`) schreibt er eine Warnung ins Log, und der Health-Check `io3_service_certificate` meldet `Degraded`, abgelaufen `Unhealthy`.
- **Sperren:** Die Seriennummer (oder den Fingerabdruck) in `SERVICE_AUTH_REVOKED` eintragen, mehrere kommagetrennt, Groß-/Kleinschreibung und Doppelpunkte egal. Danach `docker compose up -d`, damit alle Dienste die Liste übernehmen. Der betroffene Dienst bekommt mit dem Skript ein neues Zertifikat, ohne Neustart.
- **CA wechseln:** Die CA-Datei ist als einzelne Datei eingehängt, damit der CA-Schlüssel daneben nie im Container landet. Nach einer neuen CA-Datei alle Dienste neu starten.

---

## 6. Eigene Bereitstellung (ohne die mitgelieferten Compose-Dateien)

Wer die Dienste anders betreibt (eigene Compose-Dateien, Kubernetes, andere Orchestrierung), setzt dieselben Einstellungen selbst. Alle Einstellungen sind Umgebungsvariablen; `__` steht für eine Ebene der Konfiguration (`SERVICE__SERVICE_AUTH__MODE` entspricht `SERVICE:SERVICE_AUTH:MODE` in der `appsettings.json`). `<intern-Identity>` usw. sind die Adressen der internen Endpunkte, z. B. `https://io3.example.com:31001`.

**Alle Dienste:**

| Variable | Wert |
|---|---|
| `SERVICE__SERVICE_AUTH__MODE` | `SharedSecret`, `Both` oder `ClientCertificate` |
| `SERVICE__SERVICE_AUTH__CA_CERTIFICATE` | Pfad zur ausstellenden CA der Dienstzertifikate (PEM) |
| `SERVICE__SERVICE_AUTH__REVOKED` | optional: gesperrte Seriennummern oder Fingerabdrücke, kommagetrennt |
| `SERVICE__SERVICE_AUTH__EXPIRY_WARNING_DAYS` | optional: Vorwarnzeit vor Ablauf, Vorgabe `30` |
| `SERVICE__TRANSPORT__CLIENT_CERTIFICATE__PATH` | Pfad zum eigenen Dienstzertifikat (`service.crt`) |
| `SERVICE__TRANSPORT__CLIENT_CERTIFICATE__KEYPATH` | Pfad zum Schlüssel (`service.key`) |
| `SERVICE__TRANSPORT__CA_CERTIFICATE` | optional: CA der Serverzertifikate, wenn das System ihnen nicht vertraut |
| `SERVICE__ENDPOINTS__IDENTITYSERVICE__GRPCURL` | `<intern-Identity>` |

**Je nach Dienst zusätzlich:**

| Variable | Bei | Wert |
|---|---|---|
| `SERVICE__ENDPOINTS__PROJECTSERVICE__URL` | allen außer Project | `<intern-Project>` |
| `SERVICE__ENDPOINTS__IDENTITYSERVICE__URL` | allen außer Identity, Project und BFF | `<intern-Identity>` |
| `SERVICE__SERVER_AUTH__IDENTITY_SERVICE_GRPC` | Identity | `<intern-Identity>` |
| `SERVICE__ENDPOINTS__BFFCLIENTSERVICE__URL` | Project | `<intern-BFF>` |

**Interner Endpunkt bei Identity, Project und BFF:**

| Variable | Wert |
|---|---|
| `SERVICE__SERVICE_AUTH__INTERNAL_ENDPOINT` | `Internal` (Name des Kestrel-Endpunkts unten) |
| `KESTREL__ENDPOINTS__INTERNAL__URL` | z. B. `https://*:8443` |
| `KESTREL__ENDPOINTS__INTERNAL__PROTOCOLS` | `Http1AndHttp2` |
| `KESTREL__ENDPOINTS__INTERNAL__CERTIFICATE__PATH` | Serverzertifikat, wie beim öffentlichen Endpunkt |
| `KESTREL__ENDPOINTS__INTERNAL__CERTIFICATE__KEYPATH` | Schlüssel des Serverzertifikats |

Den Port des internen Endpunkts für die anderen Dienste erreichbar machen, für Browser ist er nicht nötig. Ob der Endpunkt ein Client-Zertifikat anfordert, stellt der Dienst selbst nach dem Modus ein.

**Module** (`io-module-*`): `SERVICE__ENDPOINTS__PROJECTSERVICE__SHAREDSECRET` auf das Modul-Secret (`MODULE_SHARED_SECRET`) setzen.

**Dateien:**

- Das Dienstzertifikat als Verzeichnis einhängen, nicht als einzelne Dateien. Nur so sieht der Dienst erneuerte Dateien ohne Neustart. In Kubernetes deshalb kein `subPath` für diese Dateien.
- Der Prozess des Dienstes muss den Schlüssel lesen können.
- Der Schlüssel der CA gehört auf keinen Dienst.

Die Reihenfolge der Umstellung bleibt wie in Abschnitt 4: erst alle Dienste mit Zertifikat in `Both`, dann `ClientCertificate`.

---

## 7. Fehlersuche

| Symptom | Ursache |
|---|---|
| `404` auf einer Dienst-Route (gRPC-Verwaltung, Einstellungen) von Identity, Project oder BFF | Der Aufrufer zeigt auf den öffentlichen statt den internen Port. `mtls.docker-compose.yml` ist nicht in `COMPOSE_FILE`, oder eine eigene Einstellung überschreibt die Adresse (siehe Abschnitt 2) |
| `401` bzw. `Unauthenticated` im Modus `ClientCertificate` | Kein oder kein gültiges Dienstzertifikat: Verzeichnis `<Dienstname>/` mit `service.crt` fehlt, falscher Dienstname, Zertifikat abgelaufen, gesperrt oder von einer anderen CA (Log des empfangenden Dienstes, siehe unten) |
| Verbindung zu Port 31001, 31002 oder 31012 scheitert | Die Ports sind nicht veröffentlicht (Container ohne `mtls.docker-compose.yml` gestartet) oder durch eine Firewall gesperrt |

| Meldung im Log des empfangenden Dienstes | Ursache |
|---|---|
| `Certificate validation failed` … `not issued by a configured service CA` | Zertifikat einer anderen CA: `SERVICE_AUTH_CA_CRT` zeigt nicht auf die ausstellende CA |
| `Certificate validation failed` … `chain is not valid` | Kette fehlerhaft, z. B. die ausstellende CA abgelaufen |
| `Rejected service certificate` … `has no URI SAN io3://service/<name>` | Zertifikat ohne Dienstnamen, z. B. ein Server- oder Computerzertifikat |
| `Rejected service certificate` … `has no extended key usage clientAuth` | Zertifikat ohne Client-Authentifizierung, z. B. nur für Server-Authentifizierung oder ganz ohne Angabe der Verwendung |
| `Rejected service certificate` … `is on the revocation list` | Seriennummer oder Fingerabdruck steht in `SERVICE_AUTH_REVOKED` |
| Start bricht ab: `MODE is Both, but no service CA is configured` bzw. `The service CA file … does not exist or contains no certificate` | `SERVICE_AUTH_MODE` ist `Both` oder `ClientCertificate`, aber die CA-Datei fehlt oder ist leer |
