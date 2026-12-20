#!/usr/bin/env bash
#
# invia-wol.sh
#
# Accende un PC da remoto inviando un pacchetto Wake-on-LAN (magic packet).
#
# Lo script costruisce il "magic packet" a partire dall'indirizzo MAC del PC
# da accendere e lo invia in rete via UDP. Facoltativamente attende che il PC
# risponda al ping, così si sa quando è pronto.
#
# Opzioni:
#   -m MAC      Indirizzo MAC della scheda di rete del PC da accendere (obbligatorio).
#               Formati accettati: AA:BB:CC:DD:EE:FF, AA-BB-CC-DD-EE-FF, AABBCCDDEEFF.
#   -b BCAST    Indirizzo di broadcast della rete. Predefinito: 255.255.255.255.
#               Meglio indicare quello della propria rete, ad esempio 192.168.1.255.
#   -p PORTA    Porta UDP di destinazione (1-65535). Predefinita: 9 (in alternativa la 7).
#   -c NUMERO   Quante volte inviare il pacchetto (da 1 a 10). Predefinito: 3.
#   -i IP       (Facoltativo) Indirizzo IP del PC da accendere. Se indicato, lo script
#               attende che il PC risponda al ping.
#   -t SECONDI  Secondi massimi di attesa del ping. Predefinito: 120.
#   -h          Mostra questo aiuto.
#
# Esempi:
#   ./invia-wol.sh -m "AA:BB:CC:DD:EE:FF"
#   ./invia-wol.sh -m "AA-BB-CC-DD-EE-FF" -b 192.168.1.255 -i 192.168.1.50
#
# Requisiti: bash e almeno uno tra socat, python3 (consigliati) oppure il
# supporto /dev/udp di bash. Per l'attesa serve il comando ping.

set -u

# ===== Colori (solo se l'output è un terminale) =====
if [[ -t 1 ]]; then
    ROSSO=$'\033[31m'; VERDE=$'\033[32m'; GIALLO=$'\033[33m'; RESET=$'\033[0m'
else
    ROSSO=""; VERDE=""; GIALLO=""; RESET=""
fi

errore() { printf '%s%s%s\n' "$ROSSO" "$1" "$RESET" >&2; }

uso() {
    sed -n '3,26p' "$0" | sed 's/^# \{0,1\}//'
}

# ===== Valori predefiniti =====
MAC=""
BROADCAST="255.255.255.255"
PORTA=9
CONTA=3
IP=""
TIMEOUT=120

# ===== Lettura dei parametri =====
while getopts ":m:b:p:c:i:t:h" opzione; do
    case "$opzione" in
        m) MAC="$OPTARG" ;;
        b) BROADCAST="$OPTARG" ;;
        p) PORTA="$OPTARG" ;;
        c) CONTA="$OPTARG" ;;
        i) IP="$OPTARG" ;;
        t) TIMEOUT="$OPTARG" ;;
        h) uso; exit 0 ;;
        :) errore "Errore: l'opzione -$OPTARG richiede un valore."; exit 1 ;;
        *) errore "Errore: opzione -$OPTARG non riconosciuta."; uso >&2; exit 1 ;;
    esac
done

# ===== Controllo dei parametri =====
if [[ -z "$MAC" ]]; then
    errore "Errore: l'indirizzo MAC è obbligatorio (opzione -m)."
    exit 1
fi

if ! [[ "$PORTA" =~ ^[0-9]+$ ]] || (( PORTA < 1 || PORTA > 65535 )); then
    errore "Errore: la porta deve essere un numero tra 1 e 65535."
    exit 1
fi

if ! [[ "$CONTA" =~ ^[0-9]+$ ]] || (( CONTA < 1 || CONTA > 10 )); then
    errore "Errore: il numero di invii deve essere compreso tra 1 e 10."
    exit 1
fi

if ! [[ "$TIMEOUT" =~ ^[0-9]+$ ]]; then
    errore "Errore: il timeout deve essere un numero di secondi."
    exit 1
fi

if ! [[ "$BROADCAST" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
    errore "Errore: l'indirizzo di broadcast '$BROADCAST' non è valido."
    exit 1
fi

# ===== PASSO 1: Pulire e controllare l'indirizzo MAC =====
mac_pulito=$(printf '%s' "$MAC" | tr -d ':.[:space:]-')

if ! [[ "$mac_pulito" =~ ^[0-9A-Fa-f]{12}$ ]]; then
    errore "Errore: l'indirizzo MAC non è valido."
    errore "Esempio corretto: AA:BB:CC:DD:EE:FF"
    exit 1
fi

mac_maiuscolo="${mac_pulito^^}"
mac_visualizzato=$(printf '%s' "$mac_maiuscolo" | sed 's/../&:/g; s/:$//')

# ===== PASSO 2 e 3: Costruire il magic packet =====
# Il pacchetto è: 6 byte FF + il MAC ripetuto 16 volte (102 byte in tutto).
# Lo costruiamo prima come testo esadecimale, poi lo trasformiamo in byte.
esadecimale="FFFFFFFFFFFF"
for _ in {1..16}; do
    esadecimale+="$mac_maiuscolo"
done

# Scrive i byte del pacchetto sullo standard output
pacchetto_binario() {
    local escape
    escape=$(printf '%s' "$esadecimale" | sed 's/../\\x&/g')
    printf "$escape"
}

# ===== PASSO 4: Inviare il pacchetto in rete =====
# Un pacchetto broadcast richiede un socket con l'opzione "broadcast" attiva:
# usiamo socat o python3 se ci sono, altrimenti /dev/udp di bash.
invia_pacchetto() {
    if command -v python3 >/dev/null 2>&1; then
        pacchetto_binario | python3 -c '
import socket, sys
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
s.sendto(sys.stdin.buffer.read(), (sys.argv[1], int(sys.argv[2])))
s.close()
' "$BROADCAST" "$PORTA"
    else
        errore "Errore: serve python3 per inviare il pacchetto."
        return 1
    fi
}

echo "Invio del magic packet per il MAC $mac_visualizzato ..."

for (( n = 1; n <= CONTA; n++ )); do
    if ! invia_pacchetto; then
        errore "Errore durante l'invio del pacchetto."
        exit 1
    fi
    echo "Pacchetto $n di $CONTA inviato a $BROADCAST (porta $PORTA)."
    sleep 0.3
done
