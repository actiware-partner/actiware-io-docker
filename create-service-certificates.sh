#!/usr/bin/env bash
#
# ACTIWARE.IO - Dienstzertifikate für mTLS zwischen den io3-Diensten (IO3-3661)
#
# Erstellt pro Dienst ein Client-Zertifikat mit
#   - EKU clientAuth
#   - URI-SAN io3://service/<Name>  (daraus liest der empfangende Dienst die Identität)
# und signiert es
#   - mit einer vorhandenen CA (--ca-cert/--ca-key), z. B. einer Unter-CA aus AD CS, oder
#   - mit der Dienst-CA dieses Skripts; fehlt sie, wird sie angelegt.
#
# Ablage: <out>/<Dienst>/service.crt und service.key. Jeder Dienst bekommt sein Verzeichnis als Ganzes eingehängt;
# so sieht er neue Dateien ohne Neustart (eine einzeln eingehängte Datei bliebe nach dem Tausch die alte).
#
# Erneuern: Skript erneut aufrufen. Die Dienste laden die neuen Dateien ohne Neustart.
#
# Aufruf:  ./create-service-certificates.sh [Optionen] [Dienst ...]
#   --ca-cert DATEI   Zertifikat der ausstellenden CA (PEM)
#   --ca-key DATEI    Schlüssel der ausstellenden CA (PEM)
#   --ca-dir VERZ.    Ablage der eigenen Dienst-CA (Vorgabe /aw/CAs, Dateien service-ca.crt/.key)
#   --out VERZ.       Ablage der Dienstzertifikate (Vorgabe /aw/certs/services)
#   --days N          Laufzeit der Dienstzertifikate in Tagen (Vorgabe 90)
#   Dienst ...        Dienstnamen (Vorgabe: alle Dienste)
#
# Dienstnamen: VaultService IdentityService ProjectService IntegrationFlowService WorkerQueueService AiChatService
#   WorkflowService DataFlowService ObjectStorageService ClientService BffClientService DocumentViewerService AiRagService
#   InboxService SdkService AiAgentFunctionsService NotificationService DocsService LookupService OcrService
#   AiTranscriptionService
#
set -euo pipefail

CA_CERT=""
CA_KEY=""
CA_DIR="/aw/CAs"
OUT_DIR="/aw/certs/services"
DAYS=90
CA_DAYS=3650
CERT_GROUP=3000   # Gruppe, mit der die Container die Schlüssel lesen (group_add in base.yml)
SERVICES=()
# Alle Dienste (Io3ServiceNames im io3-sdk); der Name steht als URI-SAN io3://service/<Name> im Zertifikat
ALL_SERVICES=(
  VaultService IdentityService ProjectService IntegrationFlowService WorkerQueueService AiChatService
  WorkflowService DataFlowService ObjectStorageService ClientService BffClientService DocumentViewerService AiRagService
  InboxService SdkService AiAgentFunctionsService NotificationService DocsService LookupService OcrService
  AiTranscriptionService
)

die() { echo "Fehler: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --ca-cert) CA_CERT="${2:-}"; shift 2 ;;
    --ca-key)  CA_KEY="${2:-}"; shift 2 ;;
    --ca-dir)  CA_DIR="${2:-}"; shift 2 ;;
    --out)     OUT_DIR="${2:-}"; shift 2 ;;
    --days)    DAYS="${2:-}"; shift 2 ;;
    -h|--help) sed -n '2,29p' "$0"; exit 0 ;;
    -*)        die "unbekannte Option $1" ;;
    *)         SERVICES+=("$1"); shift ;;
  esac
done

command -v openssl >/dev/null || die "openssl fehlt"
[[ "$DAYS" =~ ^[0-9]+$ ]] && [ "$DAYS" -ge 1 ] || die "--days muss eine positive Zahl sein"
[ ${#SERVICES[@]} -gt 0 ] || SERVICES=("${ALL_SERVICES[@]}")

for name in "${SERVICES[@]}"; do
  # Gleiche Regel wie ServiceIdentityDefaults.IsValidName im io3-sdk
  [[ "$name" =~ ^[A-Za-z0-9._-]{1,64}$ ]] || die "ungültiger Dienstname '$name' (A-Z, a-z, 0-9, . _ -, höchstens 64 Zeichen)"
  [[ " ${ALL_SERVICES[*]} " == *" $name "* ]] || echo "Hinweis: '$name' ist kein Name aus der Liste (--help); der Empfänger kennt den Aufrufer dann unter diesem Namen." >&2
done

umask 077
mkdir -p "$OUT_DIR"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

new_key() { openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$1" 2>/dev/null; }

# Schlüssel für die Container lesbar machen (Gruppe 3000), sonst nur für den Besitzer
share_key() {
  chmod 640 "$1"
  chgrp "$CERT_GROUP" "$1" 2>/dev/null || echo "Hinweis: Gruppe $CERT_GROUP für $2 nicht gesetzt (als root ausführen oder Rechte selbst anpassen)." >&2
}

# --- Ausstellende CA ---------------------------------------------------------
if [ -n "$CA_CERT" ] || [ -n "$CA_KEY" ]; then
  [ -f "$CA_CERT" ] && [ -f "$CA_KEY" ] || die "--ca-cert und --ca-key müssen beide auf vorhandene Dateien zeigen"
  echo "Ausstellende CA: $CA_CERT"
else
  CA_CERT="$CA_DIR/service-ca.crt"
  CA_KEY="$CA_DIR/service-ca.key"
  if [ -f "$CA_CERT" ] && [ -f "$CA_KEY" ]; then
    echo "Ausstellende CA: vorhandene Dienst-CA $CA_CERT"
  else
    [ ! -e "$CA_CERT" ] && [ ! -e "$CA_KEY" ] || die "$CA_CERT oder $CA_KEY fehlt; beide Dateien oder keine"
    mkdir -p "$CA_DIR"
    new_key "$CA_KEY"
    cat > "$TMP/ca.ext" <<EOF
basicConstraints = critical, CA:TRUE, pathlen:0
keyUsage = critical, keyCertSign, cRLSign
subjectKeyIdentifier = hash
EOF
    openssl req -new -key "$CA_KEY" -subj "/CN=ACTIWARE.IO Service CA" -out "$TMP/ca.csr"
    openssl x509 -req -in "$TMP/ca.csr" -signkey "$CA_KEY" -days "$CA_DAYS" -sha256 \
      -extfile "$TMP/ca.ext" -set_serial "0x$(openssl rand -hex 16)" -out "$CA_CERT" 2>/dev/null
    chmod 600 "$CA_KEY"
    chmod 644 "$CA_CERT"
    echo "Neue Dienst-CA angelegt: $CA_CERT (Schlüssel $CA_KEY bleibt auf dem Host, nie in Container mounten)"
  fi
fi

# --- Dienstzertifikate --------------------------------------------------------
printf '\n%-24s %-34s %s\n' "Dienst" "Seriennummer" "gültig bis"
for name in "${SERVICES[@]}"; do
  key="$TMP/$name.key"; csr="$TMP/$name.csr"; crt="$TMP/$name.crt"; ext="$TMP/$name.ext"
  new_key "$key"
  openssl req -new -key "$key" -subj "/CN=$name/O=ACTIWARE.IO Service" -out "$csr"
  cat > "$ext" <<EOF
basicConstraints = critical, CA:FALSE
keyUsage = critical, digitalSignature
extendedKeyUsage = clientAuth
subjectAltName = URI:io3://service/$name
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid
EOF
  openssl x509 -req -in "$csr" -CA "$CA_CERT" -CAkey "$CA_KEY" -days "$DAYS" -sha256 \
    -extfile "$ext" -set_serial "0x$(openssl rand -hex 16)" -out "$crt" 2>/dev/null

  # Erst beide Dateien fertig schreiben, dann im selben Verzeichnis tauschen: der Datei-Watcher liest nie eine halbe Datei
  dir="$OUT_DIR/$name"
  mkdir -p "$dir"; chmod 750 "$dir"; chgrp "$CERT_GROUP" "$dir" 2>/dev/null || true
  cp "$key" "$dir/.service.key.new"; share_key "$dir/.service.key.new" "$dir/service.key"
  cp "$crt" "$dir/.service.crt.new"; chmod 644 "$dir/.service.crt.new"
  mv -f "$dir/.service.key.new" "$dir/service.key"
  mv -f "$dir/.service.crt.new" "$dir/service.crt"

  serial="$(openssl x509 -in "$dir/service.crt" -noout -serial | cut -d= -f2)"
  until="$(openssl x509 -in "$dir/service.crt" -noout -enddate | cut -d= -f2)"
  printf '%-24s %-34s %s\n' "$name" "$serial" "$until"
done

cat <<EOF

Fertig: $OUT_DIR/<Dienst>/service.crt und service.key
Empfangende Dienste vertrauen der ausstellenden CA über SERVICE_AUTH_CA_CRT=$CA_CERT (io3/.env).
Ein Zertifikat sperren: Seriennummer in SERVICE_AUTH_REVOKED (io3/.env) eintragen, kommagetrennt.
EOF
