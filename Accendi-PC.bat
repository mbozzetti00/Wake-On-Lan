@echo off
chcp 65001 >nul
title Accendi il mio PC

rem ===== Impostazioni (le modifica l'amministratore) =====
rem SERVER = indirizzo IP o nome del server Debian
rem UTENTE = nome dell'account sul server (qui uguale al nome utente di Windows)
set SERVER=192.168.1.10
set UTENTE=%USERNAME%

echo Collegamento al server %SERVER% come %UTENTE% ...
echo Se richiesto, scrivi la password e premi Invio (mentre scrivi non appare nulla).
echo.

ssh -o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new %UTENTE%@%SERVER% /usr/local/bin/wol-mio-pc

if errorlevel 1 (
    echo.
    echo Qualcosa non ha funzionato. Controlla i messaggi qui sopra.
)

echo.
pause
