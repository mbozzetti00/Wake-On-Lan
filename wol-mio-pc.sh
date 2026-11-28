#!/usr/bin/env bash
#
# wol-mio-pc
#
# Accende il PC associato all'utente che esegue il comando.
# Il collegamento utente -> PC si trova in /etc/wol/pc.conf, che può essere
# modificato solo dall'amministratore (root). In questo modo ogni utente può
# accendere soltanto il PC che gli è stato assegnato.
#
# Installazione (come root):
#   install -m 755 wol-mio-pc.sh /usr/local/bin/wol-mio-pc

set -u

# ===== Impostazioni (le modifica l'amministratore) =====
FILE_PC="/etc/wol/pc.conf"
SCRIPT_WOL="/usr/local/bin/invia-wol"
BROADCAST="192.168.1.255"   # indirizzo di broadcast della rete dei PC
PORTA=9

utente=$(id -un)

if [[ ! -r "$FILE_PC" ]]; then
    echo "Errore: file di configurazione non trovato. Avvisa l'amministratore." >&2
    exit 1
fi

if [[ ! -x "$SCRIPT_WOL" ]]; then
    echo "Errore: script di accensione non trovato. Avvisa l'amministratore." >&2
    exit 1
fi

# Cerca la riga dell'utente (le righe che iniziano con # sono commenti)
riga=$(awk -v u="$utente" '$1 !~ /^#/ && $1 == u { print $2, $3; exit }' "$FILE_PC")

if [[ -z "$riga" ]]; then
    echo "Errore: all'utente '$utente' non è associato nessun PC. Avvisa l'amministratore." >&2
    exit 1
fi

read -r mac ip <<< "$riga"

echo "Utente: $utente"

args=(-m "$mac" -b "$BROADCAST" -p "$PORTA")
# Se nel file c'è anche l'IP, lo script attende che il PC risponda al ping
[[ -n "$ip" ]] && args+=(-i "$ip" -t 120)

exec "$SCRIPT_WOL" "${args[@]}"
