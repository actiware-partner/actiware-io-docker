---
title: Betrieb mit Docker
---

# ACTIWARE.IO mit Docker betreiben

Diese Dokumentation beschreibt die Docker-Umgebung für ACTIWARE.IO. Compose-Dateien, Beispielkonfigurationen und das Einrichtungsskript liegen im Repository [actiware-partner/actiware-io-docker](https://github.com/actiware-partner/actiware-io-docker).

Die Umgebung besteht aus zwei getrennten Stacks, die nacheinander gestartet werden:

1. **io-backend**: Infrastruktur (PostgreSQL, Redis, Solr, S3, Qdrant, Weaviate)
2. **io3**: Applikation (alle ACTIWARE.IO Services, Clients und Module)

## Schnelleinstieg

1. Repository klonen:

   ```bash
   git clone https://github.com/actiware-partner/actiware-io-docker.git
   cd actiware-io-docker
   ```

2. Geführte Einrichtung starten. Das Skript fragt die Eckdaten ab, schlägt Kennwörter vor und erzeugt beide `.env`-Dateien:

   ```bash
   ./setup.sh
   ```

3. Zertifikate bereitstellen, siehe [HTTPS-Konfiguration](./https-umstellung.md).
4. Erst `io-backend`, dann `io3` starten, siehe [Administratoren-Dokumentation](./administratoren-doku.md).

Die vollständige Schritt-für-Schritt-Anleitung mit allen Variablen, Zertifikatspfaden und dem Port-Schema steht in der [README des Repositorys](https://github.com/actiware-partner/actiware-io-docker#readme).

## Inhalte

- [Administratoren-Dokumentation](./administratoren-doku.md)
  - Verzeichnisstruktur und Compose-Dateien
  - Startreihenfolge und Abhängigkeiten
  - Image-Versionierung über ENV-Variablen
  - Update-Prozess

- [Passwortverwaltung](./passwortverwaltung.md)
  - Alle sicherheitsrelevanten Variablen beider Stacks
  - Pflichtfelder vor dem ersten Start
  - Empfehlungen zur Passwortsicherheit

- [HTTPS-Konfiguration](./https-umstellung.md)
- [mTLS zwischen den Diensten](./mtls-dienste.md)
  - Zertifikatserstellung mit OpenSSL (selbstsigniert oder CA-basiert)
  - Korrekte Ablage der Zertifikatsdateien auf dem Host
  - Einbindung in io-backend und io3
  - System als vertrauenswürdig einrichten

- [Skill Runner einschalten](./skill-runner.md)
  - Ausführungs-Container für die Skripte von Agent-Skills (optional)
  - Auskommentierten Block in `services.docker-compose.yml` einschalten
  - AiChat anbinden, Netzsperre, Prüfen

- [Verschlüsselung und KI-Aufträge](./verschluesselung-und-ki-auftraege.md)
- [Schlüssel rotieren](./schluesselrotation.md): Schlüsselringe der fünf Schlüssel der Datenbank-Verschlüsselung, Umstellen einer bestehenden `.env`
  - Schlüssel für sensible Workflows und für die AI Transcription (Pflicht)
  - Rotation in zwei Schritten, Sicherung getrennt von der Datenbank
  - KI- und Berichts-Aufträge des Workflow Service ein- und ausschalten

- [Anmelde-Adressen](./anmelde-adressen.md)
  - Welche Rücksprungadressen die Vorlage für die Anmeldung einträgt
  - Edge-Sidebar und weitere Adressen ergänzen
  - Warum man die Prüfung nicht abschalten sollte

- [Herkünfte der Clients (CORS)](./client-herkuenfte.md)
  - Welche Herkünfte BFF Client, Project Service und Identity Service aus dem Browser zulassen
  - Eigene Kunden-Domain und Edge-Sidebar eintragen (`ADDITIONAL_CLIENT_ORIGINS`)
  - Mit einer Vorab-Anfrage prüfen

- [Modul-Oberflächen im Client](./modul-oberflaechen.md)
  - Modul-Proxy des BFF einschalten (`MODULE_ORIGIN_TEMPLATE`)
  - Wildcard-DNS und Zertifikat für `*.modules.<EXTERNALADDRESS>`, lokal `*.modules.localhost`
  - CORS-Fehler der Ticket-Route verstehen und prüfen

- [Modul-Abhängigkeiten zur Laufzeit](./modul-abhaengigkeiten.md)
  - Laufzeit im SDK Service einschalten (`MODULE_DEPENDENCY_ENABLED`)
  - Voraussetzungen: Stand der Dienste, Endpunkt des Project Service, Projekte neu veröffentlichen
  - Freigaben im Designer erteilen, Entzug wirkt nach spätestens 300 Sekunden

- [Große Dateien und Upload-Grenzen](./upload-grenzen.md)
  - Grenzen für Inbox und Objekt-Anhänge im Designer, 0 = unbegrenzt
  - Technische Obergrenze (Standard 50 GiB) über Umgebungsvariablen ändern
  - Eigener Reverse Proxy: Größe, kein Zwischenspeichern, Zeitgrenzen

## Weiterführend

- [Speichermangel und unerwartete Neustarts](/handbuch/troubleshooting/out-of-memory): Speicher der Docker-VM, Speicherlimits je Container, Aufräumen von Images und Logs.
- [Betrieb in Kubernetes](/handbuch/admin-guides/kubernetes): dieselbe Plattform ohne Docker Compose.

> [!IMPORTANT]
> Lesen Sie vor dem ersten Start alle Anleitungen vollständig durch und passen Sie alle sicherheitsrelevanten Einstellungen an, bevor Sie die Umgebung starten.

Diese Seiten werden aus dem Ordner `docs/` des Repositorys automatisch in die zentrale Dokumentation übernommen. Änderungen bitte dort vornehmen.
