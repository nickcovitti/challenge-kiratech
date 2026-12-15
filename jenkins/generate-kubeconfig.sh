#!/usr/bin/env bash

set -euo pipefail

# Configurazione
CONTEXT="k3d-kiratech-wp"
NAMESPACE="wordpress"
SERVICE_ACCOUNT="jenkins"
TOKEN_DURATION="4320h"

# Percorsi
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

TEMPLATE="$SCRIPT_DIR/kubeconfig-template.yaml"
OUTPUT="${TEMP:-/tmp}/jenkins-kubeconfig.yaml"

# Verifica presenza template
if [[ ! -f "$TEMPLATE" ]]; then
    echo "Errore: template non trovato"
    exit 1
fi

# Generazione token ServiceAccount
echo "Generazione token..."

TOKEN=$(kubectl --context "$CONTEXT" create token \
    "$SERVICE_ACCOUNT" \
    -n "$NAMESPACE" \
    --duration="$TOKEN_DURATION")

# Recupero certificato CA
echo "Recupero certificato CA..."

CA=$(kubectl config view \
    --context="$CONTEXT" \
    --raw \
    --flatten \
    --minify \
    -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')

# Verifica valori recuperati
if [[ -z "$TOKEN" || -z "$CA" ]]; then
    echo "Errore: token o certificato CA mancante"
    exit 1
fi

# Lettura del template
CONFIG=$(< "$TEMPLATE")

# Sostituzione dei placeholder
CONFIG="${CONFIG//_TOKEN_/$TOKEN}"
CONFIG="${CONFIG//_CA_/$CA}"

# Generazione del kubeconfig
umask 077
printf '%s\n' "$CONFIG" > "$OUTPUT"

echo "Kubeconfig generato correttamente"
echo "Percorso: $OUTPUT"