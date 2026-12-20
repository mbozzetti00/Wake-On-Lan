# Wake on LAN

[English](#english) | [Italiano](#italiano)

## English

Scripts to **turn on your office PC with Wake on LAN**, through a Debian server that is always on and sits in the same network.

The user double-clicks `Accendi-PC.bat`: it connects to the server over SSH, and the server sends the *magic packet* to the PC assigned to that user. Each user can turn on only their own PC, and the administrator decides which PC belongs to which user.

The scripts and their messages are in Italian.

### How it works

```mermaid
flowchart LR
    A["Accendi-PC.bat<br/>(user's Windows PC)"] -->|SSH| B["wol-mio-pc<br/>(Debian server)"]
    B -->|"reads /etc/wol/pc.conf"| C["invia-wol<br/>builds the magic packet"]
    C -->|"UDP broadcast, port 9"| D["Network card<br/>of the PC that is off"]
    D --> E["The PC turns on"]
```

### Files

| File | Where it runs | What it does |
|---|---|---|
| `Accendi-PC.bat` | User's Windows PC | Connects to the server over SSH and runs `wol-mio-pc` |
| `wol-mio-pc.sh` | Debian server | Looks up the user's PC in `/etc/wol/pc.conf` and calls `invia-wol` |
| `invia-wol.sh` | Debian server | Builds the magic packet and sends it on the network over UDP |

### Requirements

- A **Debian server** that is always on, in the **same local network** as the PCs to turn on, with:
  - the SSH server (`openssh-server`);
  - `python3`, which `invia-wol` uses to send the broadcast packet;
  - one account per user, with the **same name as the user's Windows account** (the `.bat` uses `%USERNAME%`).
- **Users' Windows PCs** with the SSH client, which is built into Windows 10 and 11.
- **PCs to turn on** set up for Wake on LAN (see [Preparing the PC to turn on](#preparing-the-pc-to-turn-on)).

### Installing on the server (administrator)

As root:

```bash
apt install openssh-server python3
install -m 755 invia-wol.sh /usr/local/bin/invia-wol
install -m 755 wol-mio-pc.sh /usr/local/bin/wol-mio-pc
mkdir -p /etc/wol
install -m 644 /dev/null /etc/wol/pc.conf
```

Then open `/etc/wol/pc.conf` and write one line per user: user name, MAC address of their PC and, optionally, the PC's IP address. Lines starting with `#` are comments.

```
# user       MAC                  IP (optional)
mario        AA:BB:CC:DD:EE:FF    192.168.1.50
giulia       11-22-33-44-55-66
```

The file belongs to root and users can only read it, so nobody can change the PC assigned to them.

In `/usr/local/bin/wol-mio-pc`, check the settings at the top, especially `BROADCAST`, the broadcast address of the PCs' network (default `192.168.1.255`).

### Installing on the users' PCs

1. Open `Accendi-PC.bat` in a text editor and set `SERVER` to the IP address or name of the Debian server (default `192.168.1.10`).
2. Copy the file to the user's desktop.

To turn on their PC, the user double-clicks `Accendi-PC.bat` and, if asked, types the password of their account on the server. Nothing appears on screen while typing: this is normal.

### Running `invia-wol` directly

On the server you can also run `invia-wol` by hand, giving the MAC address:

```bash
invia-wol -m "AA:BB:CC:DD:EE:FF" -b 192.168.1.255
```

| Option | Required | Default | Meaning |
|---|---|---|---|
| `-m MAC` | Yes | – | MAC address of the network card of the PC to turn on. Accepted formats: `AA:BB:CC:DD:EE:FF`, `AA-BB-CC-DD-EE-FF`, `AABBCCDDEEFF` |
| `-b BCAST` | No | `255.255.255.255` | Broadcast address. Better to give your own network's (e.g. `192.168.1.255`) |
| `-p PORT` | No | `9` | Destination UDP port (1-65535). Port `7` is the usual alternative |
| `-c NUMBER` | No | `3` | How many times to send the packet (1-10), since UDP does not guarantee delivery |
| `-i IP` | No | – | IP address of the PC to turn on (see the note below) |
| `-t SECONDS` | No | `120` | Maximum seconds to wait for the ping (see the note below) |
| `-h` | No | – | Shows the help |

If an option is invalid, the MAC address is wrong or sending fails, the script exits with code `1`.

> **Note.** The `-i` and `-t` options are accepted and checked, but waiting for the ping is not implemented yet: the script ends right after sending the packets.

### The magic packet

A magic packet is a **102-byte** message:

| Part | Content | Size |
|---|---|---|
| Header | 6 bytes, all `0xFF` | 6 bytes |
| Body | the PC's MAC address, repeated 16 times | 6 × 16 = 96 bytes |
| **Total** | | **102 bytes** |

The network card of the PC that is off stays powered and "listens": when it receives a packet containing its own MAC address repeated 16 times, it tells the motherboard to turn on the computer. The packet travels inside a UDP datagram, usually as a broadcast on port 9 (or 7).

`invia-wol` removes `:`, `-`, `.` and spaces from the MAC address, checks that 12 hexadecimal characters are left, builds the packet and sends it with Python, turning on the broadcast option (`SO_BROADCAST`) on the socket.

### Preparing the PC to turn on

You do this once, directly on the PC to turn on:

1. **Ethernet cable.** Over Wi-Fi it usually does not work, unless the card supports Wake on Wireless LAN (WoWLAN).
2. **BIOS/UEFI.** Turn on the Wake on LAN setting (names vary: `Wake on LAN`, `Power On By PCI-E`, `Resume by PCI-E Device`...). If present, turn off `ErP`/`EuP`.
3. **Windows, network card.** In *Device Manager* > *Network adapters* > the card's properties: on the *Power Management* tab, tick *Allow this device to wake the computer* (and, if you like, *Only allow a magic packet to wake the computer*); on the *Advanced* tab, enable `Wake on Magic Packet` if present.
4. **Windows Fast Startup.** With Fast Startup on, Wake on LAN from a PC that is shut down is not supported. Microsoft advises against turning it off in general: turn it off only if you really need to.
5. **Write down the MAC address.** With `Get-NetAdapter | Select-Object Name, MacAddress, Status` in PowerShell or `ipconfig /all` (*Physical Address* line), and add it to `/etc/wol/pc.conf` on the server.

> **Note.** According to Microsoft's documentation, Wake on LAN is supported from **sleep** and **hibernation**; from a full shutdown it depends on the hardware and firmware. If it does not work from shutdown, try from sleep first.

### Limits and security

- Broadcasts **do not cross routers**: the Debian server must be in the same network (subnet) as the PCs to turn on.
- The magic packet **has no authentication**: anyone on the local network who knows the MAC address can turn on the PC. Opening a UDP port to the Internet on the router for WoL is not recommended.
- `wol-mio-pc` turns on only the PC assigned to the user, but anyone can run `invia-wol`: a user connected over SSH can run it by hand with a different MAC address.

### Troubleshooting

| Symptom | Possible cause | What to do |
|---|---|---|
| Packet sent, but the PC does not turn on | WoL not enabled in the BIOS or on the network card | Go through *Preparing the PC to turn on* again |
| Works from sleep, not from shutdown | Fast Startup, ErP/EuP, or hardware that cannot wake from a full shutdown | Turn off Fast Startup and ErP/EuP; check the manufacturer's website |
| `Accendi-PC.bat` cannot connect to the server | Wrong server IP, server off or SSH not running | Check `SERVER` in the `.bat` and that `openssh-server` is running |
| "all'utente ... non è associato nessun PC" (no PC assigned to the user) | The user's line is missing from `/etc/wol/pc.conf` | Add it: the name must match the Windows user name |
| "file di configurazione non trovato" or "script di accensione non trovato" (file not found) | Incomplete installation on the server | Go through *Installing on the server* again |
| "serve python3 per inviare il pacchetto" (python3 needed) | Python 3 not installed on the server | `apt install python3` |
| "l'indirizzo MAC non è valido" (invalid MAC address) | MAC address mistyped in `pc.conf` | It needs 12 characters from `0-9` and `A-F` |

### License

Released under the GNU GPL v2: see the [LICENSE](LICENSE) file.

### Sources

- [Wikipedia – Wake-on-LAN](https://en.wikipedia.org/wiki/Wake-on-LAN) – magic packet structure and UDP ports
- [Microsoft – Wake on LAN (WOL) behavior in Windows 10](https://learn.microsoft.com/troubleshoot/windows-client/deployment/wake-on-lan-feature) – WoL, power states and Fast Startup

---

## Italiano

Script per **accendere il proprio PC dell'ufficio con il Wake on LAN**, passando da un server Debian sempre acceso nella stessa rete.

L'utente fa doppio clic su `Accendi-PC.bat`: il file si collega in SSH al server, che invia il *magic packet* al PC assegnato a quell'utente. Ogni utente accende solo il proprio PC, e l'abbinamento utente → PC lo decide l'amministratore.

### Come funziona

```mermaid
flowchart LR
    A["Accendi-PC.bat<br/>(PC Windows dell'utente)"] -->|SSH| B["wol-mio-pc<br/>(server Debian)"]
    B -->|"legge /etc/wol/pc.conf"| C["invia-wol<br/>costruisce il magic packet"]
    C -->|"UDP broadcast, porta 9"| D["Scheda di rete<br/>del PC spento"]
    D --> E["Il PC si accende"]
```

### I file

| File | Dove si usa | Cosa fa |
|---|---|---|
| `Accendi-PC.bat` | PC Windows dell'utente | Si collega in SSH al server ed esegue `wol-mio-pc` |
| `wol-mio-pc.sh` | Server Debian | Trova il PC dell'utente in `/etc/wol/pc.conf` e chiama `invia-wol` |
| `invia-wol.sh` | Server Debian | Costruisce il magic packet e lo invia in rete via UDP |

### Requisiti

- **Server Debian** sempre acceso, nella **stessa rete locale** dei PC da accendere, con:
  - il server SSH (`openssh-server`);
  - `python3`, che `invia-wol` usa per inviare il pacchetto in broadcast;
  - un account per ogni utente, con lo **stesso nome dell'utente Windows** (il `.bat` usa `%USERNAME%`).
- **PC Windows degli utenti** con il client SSH, già incluso in Windows 10 e 11.
- **PC da accendere** predisposti per il Wake on LAN (vedi [Preparare il PC da accendere](#preparare-il-pc-da-accendere)).

### Installazione sul server (amministratore)

Come root:

```bash
apt install openssh-server python3
install -m 755 invia-wol.sh /usr/local/bin/invia-wol
install -m 755 wol-mio-pc.sh /usr/local/bin/wol-mio-pc
mkdir -p /etc/wol
install -m 644 /dev/null /etc/wol/pc.conf
```

Poi apri `/etc/wol/pc.conf` e scrivi una riga per ogni utente: nome utente, MAC del suo PC e, se vuoi, l'IP del PC. Le righe che iniziano con `#` sono commenti.

```
# utente     MAC                  IP (facoltativo)
mario        AA:BB:CC:DD:EE:FF    192.168.1.50
giulia       11-22-33-44-55-66
```

Il file appartiene a root e gli utenti possono solo leggerlo: nessuno può cambiare il PC che gli è stato assegnato.

In `/usr/local/bin/wol-mio-pc` controlla le impostazioni in alto, soprattutto `BROADCAST`, l'indirizzo di broadcast della rete dei PC (predefinito `192.168.1.255`).

### Installazione sui PC degli utenti

1. Apri `Accendi-PC.bat` con un editor di testo e metti in `SERVER` l'IP o il nome del server Debian (predefinito `192.168.1.10`).
2. Copia il file sul desktop dell'utente.

Per accendere il PC l'utente fa doppio clic su `Accendi-PC.bat` e, se richiesto, scrive la password del suo account sul server. Mentre la scrive non compare nulla: è normale.

### Usare `invia-wol` direttamente

Sul server si può anche lanciare `invia-wol` a mano, indicando il MAC:

```bash
invia-wol -m "AA:BB:CC:DD:EE:FF" -b 192.168.1.255
```

| Opzione | Obbligatoria | Predefinito | Significato |
|---|---|---|---|
| `-m MAC` | Sì | – | MAC della scheda di rete del PC da accendere. Formati accettati: `AA:BB:CC:DD:EE:FF`, `AA-BB-CC-DD-EE-FF`, `AABBCCDDEEFF` |
| `-b BCAST` | No | `255.255.255.255` | Indirizzo di broadcast. Meglio indicare quello della propria rete (es. `192.168.1.255`) |
| `-p PORTA` | No | `9` | Porta UDP di destinazione (1-65535). In alternativa si usa la `7` |
| `-c NUMERO` | No | `3` | Quante volte inviare il pacchetto (1-10), perché UDP non garantisce la consegna |
| `-i IP` | No | – | IP del PC da accendere (vedi nota sotto) |
| `-t SECONDI` | No | `120` | Secondi massimi di attesa del ping (vedi nota sotto) |
| `-h` | No | – | Mostra l'aiuto |

Se un'opzione non è valida, il MAC è sbagliato o l'invio fallisce, lo script termina con codice di uscita `1`.

> **Nota.** Le opzioni `-i` e `-t` vengono accettate e controllate, ma l'attesa del ping non è ancora implementata: lo script termina subito dopo aver inviato i pacchetti.

### Il magic packet

Un magic packet è un messaggio di **102 byte**:

| Parte | Contenuto | Dimensione |
|---|---|---|
| Intestazione | 6 byte tutti uguali a `0xFF` | 6 byte |
| Corpo | l'indirizzo MAC del PC, ripetuto 16 volte | 6 × 16 = 96 byte |
| **Totale** | | **102 byte** |

La scheda di rete del PC spento resta alimentata e "ascolta": quando riceve un pacchetto che contiene il proprio MAC ripetuto 16 volte, avvisa la scheda madre di accendere il computer. Il pacchetto viaggia dentro un datagramma UDP, di solito in broadcast sulla porta 9 (o 7).

`invia-wol` toglie dal MAC `:`, `-`, `.` e spazi, controlla che restino 12 caratteri esadecimali, costruisce il pacchetto e lo invia con Python, attivando sul socket l'opzione broadcast (`SO_BROADCAST`).

### Preparare il PC da accendere

Si fa una volta sola, direttamente sul PC da accendere:

1. **Cavo Ethernet.** Con il Wi-Fi di solito non funziona, a meno che la scheda supporti il Wake on Wireless (WoWLAN).
2. **BIOS/UEFI.** Attiva la voce del Wake on LAN (i nomi cambiano: `Wake on LAN`, `Power On By PCI-E`, `Resume by PCI-E Device`...). Se presente, disattiva `ErP`/`EuP`.
3. **Windows, scheda di rete.** In *Gestione dispositivi* > *Schede di rete* > proprietà della scheda: nella scheda *Risparmio energia* spunta *Consenti al dispositivo di riattivare il computer* (e, se vuoi, *Consenti solo ai magic packet...*); nella scheda *Avanzate* abilita `Wake on Magic Packet` se presente.
4. **Avvio rapido di Windows.** Con l'avvio rapido attivo il Wake on LAN da PC spento non è supportato. Microsoft ne sconsiglia la disattivazione in generale: toglilo solo se serve davvero.
5. **Annota il MAC.** Con `Get-NetAdapter | Select-Object Name, MacAddress, Status` in PowerShell oppure `ipconfig /all` (riga *Indirizzo fisico*), e aggiungilo a `/etc/wol/pc.conf` sul server.

> **Nota.** Secondo la documentazione Microsoft il Wake on LAN è supportato dalla **sospensione** e dall'**ibernazione**; dall'arresto completo dipende dall'hardware e dal firmware. Se da spento non funziona, prova prima dalla sospensione.

### Limiti e sicurezza

- Il broadcast **non attraversa i router**: il server Debian deve stare nella stessa rete (subnet) dei PC da accendere.
- Il magic packet **non ha autenticazione**: chiunque sia nella rete locale e conosca il MAC può accendere il PC. Sconsigliato aprire sul router una porta UDP verso Internet per il WoL.
- `wol-mio-pc` accende solo il PC assegnato all'utente, ma `invia-wol` è eseguibile da tutti: un utente collegato in SSH può lanciarlo a mano con un altro MAC.

### Risoluzione dei problemi

| Sintomo | Possibile causa | Cosa fare |
|---|---|---|
| Pacchetto inviato, ma il PC non si accende | WoL non abilitato nel BIOS o nella scheda di rete | Ripeti la sezione *Preparare il PC da accendere* |
| Funziona dalla sospensione, non da spento | Avvio rapido, ErP/EuP, o hardware che non supporta il risveglio da arresto completo | Disattiva avvio rapido ed ErP/EuP; controlla il sito del produttore |
| `Accendi-PC.bat` non si collega al server | IP del server sbagliato, server spento o SSH non attivo | Controlla `SERVER` nel `.bat` e che `openssh-server` sia attivo |
| "all'utente ... non è associato nessun PC" | Manca la riga dell'utente in `/etc/wol/pc.conf` | Aggiungila: il nome deve essere uguale all'utente Windows |
| "file di configurazione non trovato" o "script di accensione non trovato" | Installazione sul server incompleta | Ripeti la sezione *Installazione sul server* |
| "serve python3 per inviare il pacchetto" | Python 3 non installato sul server | `apt install python3` |
| "l'indirizzo MAC non è valido" | MAC scritto male in `pc.conf` | Servono 12 caratteri tra `0-9` e `A-F` |

### Licenza

Distribuito con licenza GNU GPL v2: vedi il file [LICENSE](LICENSE).

### Fonti

- [Wikipedia – Wake-on-LAN](https://en.wikipedia.org/wiki/Wake-on-LAN) – struttura del magic packet e porte UDP
- [Microsoft – Wake on LAN (WOL) behavior in Windows 10](https://learn.microsoft.com/troubleshoot/windows-client/deployment/wake-on-lan-feature) – WoL, stati di alimentazione e avvio rapido
