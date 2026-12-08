---
title: mTLS zwischen den Diensten
---

# mTLS zwischen den Diensten

Die io3-Dienste weisen sich untereinander standardmäßig mit einem gemeinsamen Shared Secret aus. Alternativ kann jeder Dienst ein eigenes Client-Zertifikat vorzeigen (mTLS). Der empfangende Dienst erkennt den Aufrufer dann am Zertifikat, und ein abgegriffenes Secret genügt nicht mehr.

> **Stand (Stufe 1):** Nur der **Vault Service** nimmt Zertifikate an. **Project** und **Integration Flow** rufen ihn mit ihrem Dienstzertifikat auf. Alle anderen Dienste bleiben beim Shared Secret. Das Shared Secret bleibt deshalb in `io3/.env` gesetzt.
>
> Vault wird von fast allen Diensten aufgerufen (Worker Queue, Workflow, Inbox, Data Flow, AI-Dienste usw.). In Stufe 1 ist für einen laufenden Betrieb deshalb nur **`Both`** sinnvoll. `ClientCertificate` sperrt jeden Aufrufer ohne Dienstzertifikat aus und ist erst möglich, wenn alle Dienste ein Zertifikat vorzeigen. Bis dahin nur zum Testen verwenden.

---

## 1. Modi

| `SERVICE_AUTH_MODE` | Vault nimmt an | Wofür |
|---|---|---|
| `SharedSecret` | nur das Shared Secret | Standard, Verhalten wie bisher |
| `Both` | Shared Secret oder Dienstzertifikat | Umstellung: erst alle Aufrufer mit Zertifikat ausstatten |
| `ClientCertificate` | nur ein Dienstzertifikat; ohne Zertifikat scheitert schon der Verbindungsaufbau | Zielzustand, sobald alle Aufrufer ein Zertifikat haben |

Ein Dienstzertifikat gilt nur, wenn
- es von einer der eingetragenen ausstellenden CAs stammt (`SERVICE_AUTH_CA_CRT`). Der übergeordneten Root wird nicht vertraut, sonst würden z. B. die Computerzertifikate einer Domäne mitgelten.
- es die Verwendung **Client-Authentifizierung** (EKU clientAuth) erlaubt.
- es den Dienstnamen als URI im SAN trägt: `io3://service/<Dienst>`.
- es gültig und nicht gesperrt ist (`SERVICE_AUTH_REVOKED`).

Dienstnamen: `VaultService`, `ProjectService`, `IntegrationFlow`.

---

## 2. Zertifikate bereitstellen

Woher die Zertifikate kommen, entscheidet die Installation. Das Skript im Hauptverzeichnis erzeugt sie in beiden Fällen:

**Mit einer vorhandenen CA** (z. B. einer Unter-CA aus AD CS oder einer eigenen PKI):

```bash
sudo ./create-service-certificates.sh --ca-cert /pfad/unter-ca.crt --ca-key /pfad/unter-ca.key
```

Danach in `io3/.env` `SERVICE_AUTH_CA_CRT=/pfad/unter-ca.crt` setzen.

**Ohne eigene PKI**: Das Skript legt eine eigene Dienst-CA an (`/aw/CAs/service-ca.crt` und `.key`):

```bash
sudo ./create-service-certificates.sh
```

Das Skript legt pro Dienst ein Verzeichnis `/aw/certs/services/<Dienst>/` mit `service.crt` und `service.key` an. Jeder Dienst bekommt nur sein eigenes Verzeichnis eingehängt, als Ganzes: Nur so sieht er erneuerte Dateien ohne Neustart. Die Laufzeit ist 90 Tage, mit `--days` einstellbar. Am Ende zeigt es die Seriennummern. Mit `sudo` gehören die Schlüssel der Gruppe 3000, unter der die Container lesen. Der Schlüssel der CA wird nie in einen Container gemountet.

Wer die Zertifikate selbst ausstellt (z. B. aus einer AD-CS-Vorlage), braucht dieselben Merkmale: EKU clientAuth, URI-SAN `io3://service/<Dienst>`, PEM-Dateien `service.crt` und `service.key` im Verzeichnis des Dienstes. Beim Austausch die neuen Dateien erst im selben Verzeichnis ablegen und dann umbenennen, damit der Dienst nie eine halbe Datei liest.

---

## 3. Einschalten

In `io3/.env`:

```bash
COMPOSE_FILE=docker-compose.yml:mtls.docker-compose.yml
SERVICE_AUTH_MODE=Both
```

```bash
cd io3 && docker compose up -d io-vault-service io-project-service io-integration-flow-service
```

Danach prüfen, ob Veröffentlichen und die Vault-Knoten im Integration Flow funktionieren. Im Vault-Log stehen die Aufrufe von Project und Integration Flow dann mit `service:ProjectService` bzw. `service:IntegrationFlow`.

Den Zielzustand erst einstellen, wenn alle Dienste, die Vault aufrufen, ein Dienstzertifikat haben (siehe Stand oben):

```bash
SERVICE_AUTH_MODE=ClientCertificate
VAULT_SHARED_SECRET_FOR_CALLERS=
```

`VAULT_SHARED_SECRET_FOR_CALLERS=` (leer) sorgt dafür, dass Project und Integration Flow das Shared Secret nicht mehr an Vault senden. Danach die drei Dienste erneut mit `docker compose up -d` starten.

Zurück: `SERVICE_AUTH_MODE=SharedSecret` setzen und `VAULT_SHARED_SECRET_FOR_CALLERS` entfernen, oder `mtls.docker-compose.yml` wieder aus `COMPOSE_FILE` nehmen.

---

## 4. Erneuern und sperren

- **Erneuern:** Das Skript erneut ausführen, mit derselben CA, auch für einzelne Dienste (`./create-service-certificates.sh ProjectService`). Die Dienste lesen die neuen Dateien ohne Neustart, nach wenigen Sekunden. Neue Verbindungen nutzen das neue Zertifikat sofort. Bereits offene Verbindungen behalten das alte, bis sie neu aufgebaut werden. Deshalb rechtzeitig vor Ablauf erneuern.
- **Ablauf:** Vault prüft sein eigenes Dienstzertifikat und die Dienst-CAs beim Start und danach täglich. Ab 30 Tagen Restlaufzeit (`SERVICE__SERVICE_AUTH__EXPIRY_WARNING_DAYS`) schreibt Vault eine Warnung ins Log, und der Health-Check `io3_service_certificate` meldet `Degraded`, abgelaufen `Unhealthy`.
- **Sperren:** Die Seriennummer (oder den Fingerabdruck) in `SERVICE_AUTH_REVOKED` eintragen, mehrere kommagetrennt, Groß-/Kleinschreibung und Doppelpunkte egal. Danach Vault neu starten. Der betroffene Dienst bekommt mit dem Skript ein neues Zertifikat, ohne Neustart.
- **CA wechseln:** Die CA-Datei ist als einzelne Datei eingehängt, damit der CA-Schlüssel daneben nie im Container landet. Nach einer neuen CA-Datei Vault neu starten.

---

## 5. Fehlersuche

| Meldung im Vault-Log | Ursache |
|---|---|
| `Certificate validation failed` … `UntrustedRoot` oder `PartialChain` | Zertifikat einer anderen CA: `SERVICE_AUTH_CA_CRT` zeigt nicht auf die ausstellende CA |
| `Rejected service certificate` … `has no URI SAN io3://service/<name>` | Zertifikat ohne Dienstnamen, z. B. ein Server- oder Computerzertifikat |
| `Certificate validation failed` … `NotValidForUsage` | Zertifikat mit anderer Verwendung, z. B. nur Server-Authentifizierung |
| `Rejected service certificate` … `has no extended key usage clientAuth` | Zertifikat ganz ohne Angabe der Verwendung |
| `Rejected service certificate` … `is on the revocation list` | Seriennummer oder Fingerabdruck steht in `SERVICE_AUTH_REVOKED` |
| Start bricht ab: `MODE is Both, but no service CA is configured` bzw. `The service CA file … does not exist or contains no certificate` | `SERVICE_AUTH_MODE` ist `Both` oder `ClientCertificate`, aber die CA-Datei fehlt oder ist leer |

Scheitert ein Aufrufer mit „Unauthenticated“, fehlt ihm im Modus `ClientCertificate` das Dienstzertifikat. Dann ist `mtls.docker-compose.yml` nicht in `COMPOSE_FILE`, oder das Verzeichnis `<Dienst>/` mit `service.crt` fehlt.
