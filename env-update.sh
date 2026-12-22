#!/usr/bin/env bash
#
# Baut beim Update aus der .env.example eine neue .env und übernimmt dabei die
# Werte der bestehenden .env. Die .env.example wird nur gelesen.
#
# Aufruf:  ./env-update.sh [Verzeichnis]     (Standard: aktuelles Verzeichnis)
#
# Ablauf:
#   1. Weichen VERSION_*-Werte von der Vorlage ab, wird gefragt, welche gelten.
#   2. Jede leere Variable wird mit ihrem Absatz angezeigt und kann direkt
#      ausgefüllt werden (Enter lässt sie leer).
#   3. Die neue .env wird geschrieben. Abbruch mit Strg+C ändert nichts.
#
# Regeln:
#   - Ein gefüllter Wert aus der alten .env gewinnt, sonst gilt die Vorlage.
#   - Platzhalter wie <PASSWORD> gelten als leer und werden leer geschrieben.
#   - Variablen, die neu in der Vorlage sind (z. B. ein neues Produkt), werden
#     übernommen und gemeldet.
#   - Variablen, die es nur in der alten .env gibt, werden unten angehängt.
#   - Die alte .env wird vorher als .env.bak-<Zeitstempel> gesichert.
#   - Werte über mehrere Zeilen werden nicht unterstützt.
#
set -euo pipefail
umask 077

die()  { printf 'Fehler: %s\n' "$*" >&2; exit 1; }
warn() { printf '! %s\n' "$*" >&2; }

[ "$#" -le 1 ] || die "Aufruf: $0 [Verzeichnis]"
dir="${1:-.}"
env_file="$dir/.env"
example="$dir/.env.example"

[ -f "$env_file" ] || die "Keine .env gefunden: $env_file"
[ -f "$example" ]  || die "Keine .env.example gefunden: $example"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

tr -d '\r' < "$env_file" > "$tmp/alt"
tr -d '\r' < "$example"  > "$tmp/vorlage"
: > "$tmp/neu"
: > "$tmp/zusatz"
: > "$tmp/neue"
: > "$tmp/versionen"
: > "$tmp/aus_vorlage"

# Gemeinsame awk-Funktionen
AWK_LIB='
  # Name der Variable, wenn die Zeile eine Zuweisung ist, sonst leer
  function name(line,   k) {
    if (line !~ /^[ \t]*[A-Za-z_][A-Za-z0-9_.-]*[ \t]*=/) return ""
    k = substr(line, 1, index(line, "=") - 1)
    gsub(/[ \t]/, "", k)
    return k
  }
  # Name einer auskommentierten Zuweisung wie "# KEY=Wert"
  function commented(line) {
    if (line !~ /^#[ \t]?[A-Za-z_][A-Za-z0-9_.-]*=/) return ""
    sub(/^#[ \t]?/, "", line)
    return name(line)
  }
  function value(line) { return substr(line, index(line, "=") + 1) }
  function is_empty(v) {
    sub(/^[ \t]+/, "", v)
    if (v ~ /^#/) return 1
    sub(/[ \t]+#.*$/, "", v)
    sub(/[ \t]+$/, "", v)
    if (v == "\"\"" || v == "\047\047") return 1
    gsub(/^["\047]|["\047]$/, "", v)
    return (v == "" || v ~ /^<[^<>]*>$/)
  }
  function secret(k) { return k ~ /(PASS|SECRET|KEY|TOKEN)/ }
'

# -----------------------------------------------------------------------------
# 1. Versionen
# -----------------------------------------------------------------------------
# Altes Format "VERSION_TAG_X=9" auf "VERSION_X=solr:9" umstellen: der Image-Name
# kommt aus der Vorlage, der Tag aus der alten .env.
awk -v info="$tmp/umgestellt" "$AWK_LIB"'
  pass == 1 { k = name($0); if (k ~ /^VERSION_/) tpl[k] = value($0); next }
  pass == 2 { k = name($0); if (k != "") has[k] = 1; next }
  {
    k = name($0)
    if (k ~ /^VERSION_TAG_/) {
      new = k; sub(/^VERSION_TAG_/, "VERSION_", new)
      tag = value($0); sub(/[ \t]+$/, "", tag); gsub(/^["\047]|["\047]$/, "", tag)
      image = tpl[new]
      if (!(new in has) && !is_empty(tag) && sub(/:[^:\/]*$/, "", image)) {
        print k "=" tag "  ->  " new "=" image ":" tag > info
        print new "=" image ":" tag
        next
      }
    }
    print
  }
' pass=1 "$tmp/vorlage" pass=2 "$tmp/alt" pass=3 "$tmp/alt" > "$tmp/alt.1"
mv "$tmp/alt.1" "$tmp/alt"

if [ -s "$tmp/umgestellt" ]; then
  printf '\n===== Altes Versionsformat umgestellt =====\n\n'
  cat "$tmp/umgestellt"
  printf '\nHat sich das Image geändert (nicht nur der Tag), nimm unten den Wert aus der Vorlage.\n'
fi

awk "$AWK_LIB"'
  pass == 1 { k = name($0); if (k != "") old[k] = value($0); next }
  {
    k = name($0)
    if (k != "") { if (!(k in act)) order[++n] = k; act[k] = value($0); next }
    k = commented($0)
    if (k != "") { line = $0; sub(/^#[ \t]?/, "", line); if (!(k in com)) corder[++m] = k; com[k] = value(line) }
  }
  function diff(k, v,   a, b) {
    if (k !~ /^VERSION_/ || !(k in old)) return
    a = old[k]; b = v
    sub(/[ \t]+$/, "", a); sub(/[ \t]+$/, "", b)
    if (!is_empty(a) && !is_empty(b) && a != b) print k "\t" a "\t" b
  }
  END {
    for (i = 1; i <= n; i++) diff(order[i], act[order[i]])
    for (i = 1; i <= m; i++) if (!(corder[i] in act)) diff(corder[i], com[corder[i]])
  }
' pass=1 "$tmp/alt" pass=2 "$tmp/vorlage" > "$tmp/versionen"

ask() { # Prompt, Ergebnis in REPLY
  printf '%s' "$1"
  IFS= read -r REPLY || { printf '\n'; die "Eingabe beendet, nichts wurde geschrieben."; }
}

if [ -s "$tmp/versionen" ]; then
  printf '\n===== Abweichende Versionen =====\n\n'
  while IFS=$'\t' read -r key alt neu; do
    printf '%s\n  vorhanden: %s\n  Vorlage:   %s\n' "$key" "$alt" "$neu"
  done < "$tmp/versionen"
  while :; do
    ask $'\n[v] vorhandene behalten  [n] neue aus .env.example  [e] einzeln entscheiden  (Enter = v): '
    case "${REPLY:-v}" in
      v|V) break ;;
      n|N) cut -f1 "$tmp/versionen" > "$tmp/aus_vorlage"; break ;;
      e|E)
        while IFS=$'\t' read -r key alt neu <&3; do
          while :; do
            ask "$key: neue Version aus der Vorlage übernehmen? [j/N]: "
            case "${REPLY:-n}" in
              j|J) printf '%s\n' "$key" >> "$tmp/aus_vorlage"; break ;;
              n|N) break ;;
              *) warn "Bitte j oder n eingeben." ;;
            esac
          done
        done 3< "$tmp/versionen"
        break ;;
      *) warn "Bitte v, n oder e eingeben." ;;
    esac
  done
fi

# -----------------------------------------------------------------------------
# Neue Datei zusammenbauen
# -----------------------------------------------------------------------------
awk -v neu="$tmp/neu" -v zusatz="$tmp/zusatz" -v neue="$tmp/neue" "$AWK_LIB"'
  function emit(line) { print line > neu }

  pass == 0 { take[$0] = 1; next }      # Versionen, die aus der Vorlage kommen
  pass == 1 {                           # alte .env, bei Doppelten gilt die letzte
    k = name($0)
    if (k != "") {
      if (!(k in old)) order[++count] = k
      old[k] = value($0)
    }
    next
  }
  pass == 2 {                           # aktive Variablen der Vorlage
    k = name($0)
    if (k != "") active[k] = 1
    next
  }
  {                                     # neue Datei aufbauen
    k = name($0)
    if (k != "") {
      if (!(k in old) && !(k in used)) print (k ~ /^VERSION_/ ? $0 : k) > neue
      used[k] = 1
      if ((k in old) && !is_empty(old[k]) && !(k in take)) emit(k "=" old[k])
      else if (is_empty(value($0)))                        emit(k "=")
      else                                                 emit($0)
      next
    }
    k = commented($0)
    if (k != "" && !(k in active) && !(k in used) && (k in old)) {
      used[k] = 1
      if (k in take)          { line = $0; sub(/^#[ \t]?/, "", line); emit(line); next }
      if (!is_empty(old[k]))  { emit(k "=" old[k]); next }
    }
    emit($0)
  }
  END {
    for (i = 1; i <= count; i++) {
      k = order[i]
      if (!(k in used)) print k "=" old[k] > zusatz
    }
  }
' pass=0 "$tmp/aus_vorlage" pass=1 "$tmp/alt" pass=2 "$tmp/vorlage" pass=3 "$tmp/vorlage"

if [ -s "$tmp/neue" ]; then
  printf '\n===== Neu in der .env.example =====\n\n'
  cat "$tmp/neue"
fi

# -----------------------------------------------------------------------------
# 2. Leere Variablen ausfüllen
# -----------------------------------------------------------------------------
# Zeilennummer und Name jeder leeren Variable (vor dem Anhängen der Zusätze)
awk "$AWK_LIB"'
  { k = name($0); if (k != "" && is_empty(value($0)) && !(k in seen)) { seen[k] = 1; print NR "\t" k } }
' "$tmp/neu" > "$tmp/leer"

# Absatz um eine Zeile anzeigen, Kennwörter darin verdeckt
show_paragraph() { # Zeilennummer
  awk -v at="$1" "$AWK_LIB"'
    { line[NR] = $0 }
    END {
      for (s = at; s > 1 && line[s-1] !~ /^[ \t]*$/; s--) ;
      for (e = at; e < NR && line[e+1] !~ /^[ \t]*$/; e++) ;
      for (i = s; i > 1; i--)
        if (line[i-1] ~ /^# ====/ && line[i] !~ /^# ====/ && line[i+1] ~ /^# ====/) {
          if (i < s) print line[i]
          break
        }
      for (i = s; i <= e; i++) {
        k = name(line[i])
        if (k != "" && secret(k) && !is_empty(value(line[i]))) print k "=********"
        else print line[i]
      }
    }
  ' "$tmp/neu"
}

paragraph_start() { # Zeilennummer -> erste Zeile ihres Absatzes
  awk -v at="$1" 'NR <= at && /^[ \t]*$/ { s = NR } END { print s + 1 }' "$tmp/neu"
}

set_value() { # KEY, Wert: setzt alle Zeilen KEY= in der neuen Datei
  K="$1" V="$2" awk "$AWK_LIB"'
    name($0) == ENVIRON["K"] { print ENVIRON["K"] "=" ENVIRON["V"]; next }
    { print }
  ' "$tmp/neu" > "$tmp/neu.1"
  mv "$tmp/neu.1" "$tmp/neu"
}

still_empty=()
if [ -s "$tmp/leer" ]; then
  printf '\n===== Leere Variablen (%s) =====\n' "$(wc -l < "$tmp/leer" | tr -d ' ')"
  printf 'Wert eingeben oder mit Enter leer lassen. Kennwörter und Schlüssel werden nicht angezeigt.\n'
  last=''
  while IFS=$'\t' read -r nr key <&3; do
    start="$(paragraph_start "$nr")"
    if [ "$start" != "$last" ]; then
      printf '\n----------------------------------------\n'
      show_paragraph "$nr"
      printf -- '----------------------------------------\n'
      last=$start
    fi
    while :; do
      if [[ "$key" =~ (PASS|SECRET|KEY|TOKEN) ]]; then
        printf '%s (leer, Eingabe unsichtbar): ' "$key"
        IFS= read -r -s REPLY || { printf '\n'; die "Eingabe beendet, nichts wurde geschrieben."; }
        printf '\n'
      else
        ask "$key (leer): "
      fi
      # $ würde von docker compose ersetzt, " #" als Kommentar gelesen
      case "$REPLY" in
        \'*\') break ;;
        *'$'* | *' #'* | '#'*) warn "\$ und # nur in einfachen Anführungszeichen: 'Wert'" ;;
        *) break ;;
      esac
    done
    if [ -n "$REPLY" ]; then
      set_value "$key" "$REPLY"
    else
      still_empty+=("$key")
    fi
  done 3< "$tmp/leer"
else
  printf '\nKeine leeren Variablen.\n'
fi

# -----------------------------------------------------------------------------
# 3. Schreiben
# -----------------------------------------------------------------------------
if [ -s "$tmp/zusatz" ]; then
  {
    printf '\n# Nicht in der .env.example enthalten, aus der alten .env übernommen\n'
    cat "$tmp/zusatz"
  } >> "$tmp/neu"
  printf '\n===== Nur in der alten .env (unten angehängt) =====\n\n'
  sed 's/=.*//' "$tmp/zusatz"
fi

if [ "${#still_empty[@]}" -gt 0 ]; then
  printf '\n===== Weiterhin leer =====\n\n'
  printf '%s\n' "${still_empty[@]}"
fi

if cmp -s "$tmp/neu" "$env_file"; then
  printf '\nKeine Änderung: %s\n' "$env_file"
  exit 0
fi

backup="$env_file.bak-$(date +%Y%m%d-%H%M%S)"
cp -p "$env_file" "$backup"
# cat statt mv: Rechte und Eigentümer der bestehenden .env bleiben erhalten
cat "$tmp/neu" > "$env_file"

printf '\nGeschrieben: %s\nSicherung:   %s\n' "$env_file" "$backup"
