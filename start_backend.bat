@echo off
REM Siempre trabaja desde su propia carpeta (vale doble clic o ruta).
cd /d "%~dp0"
REM Levanta los 4 microservicios Restaurante XYZ (puertos 8001 a 8004).
REM Usa php del PATH y si no existe recurre al de XAMPP.
REM Cada servicio se abre en su propia terminal con su carpeta public como raiz.

set "PHPBIN=php"
where php >nul 2>&1 || set "PHPBIN=C:\xampp\php\php.exe"

start "sms-auth :8001" cmd /k "cd /d %~dp0sms-auth && "%PHPBIN%" -S 127.0.0.1:8001 -t public"
start "sms-reservas :8002" cmd /k "cd /d %~dp0sms-reservas && "%PHPBIN%" -S 127.0.0.1:8002 -t public"
start "sms-productos :8003" cmd /k "cd /d %~dp0sms-productos && "%PHPBIN%" -S 127.0.0.1:8003 -t public"
start "sms-pedidos :8004" cmd /k "cd /d %~dp0sms-pedidos && "%PHPBIN%" -S 127.0.0.1:8004 -t public"
