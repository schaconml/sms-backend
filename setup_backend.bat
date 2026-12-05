@echo off
REM Siempre trabaja desde su propia carpeta (vale doble clic o ruta).
cd /d "%~dp0"
REM ============================================================
REM  Restaurante XYZ - configuracion inicial del backend
REM  Deja listo un equipo nuevo en 4 pasos:
REM   1) Inicializa los submodulos (sms-auth, sms-reservas,
REM      sms-productos, sms-pedidos)
REM   2) Crea cada .env desde su .env.example (sin pisar el tuyo)
REM   3) Instala vendor/ con Composer (no se sube a Git)
REM   4) Crea las 4 bases e importa database/schema.sql (MySQL encendido)
REM  Al terminar, levanta todo con start_backend.bat
REM ============================================================
setlocal EnableDelayedExpansion

REM ---------- Deteccion de rutas (app + XAMPP) ----------
set "APP_BACKEND=%~dp0"
if "%APP_BACKEND:~-1%"=="\" set "APP_BACKEND=%APP_BACKEND:~0,-1%"
echo  APP_BACKEND : %APP_BACKEND%

set "PHPBIN=php"
where php >nul 2>&1
if %errorlevel% neq 0 (
  REM Deriva XAMPP desde ...\htdocs\... si la app esta ahi
  set "PHPBIN="
  powershell -NoProfile -Command "$p='%APP_BACKEND%'; $i=$p.ToLower().IndexOf('\htdocs\'); if ($i -gt 0) { $c=Join-Path $p.Substring(0,$i) 'php\php.exe'; if (Test-Path $c) { Write-Output $c } }" > "%TEMP%\xyz_php_path.txt" 2>nul
  for /f "usebackq delims=" %%P in ("%TEMP%\xyz_php_path.txt") do set "PHPBIN=%%P"
  if not defined PHPBIN if exist "%~d0\xampp\php\php.exe" set "PHPBIN=%~d0\xampp\php\php.exe"
  if not defined PHPBIN if exist "C:\xampp\php\php.exe" set "PHPBIN=C:\xampp\php\php.exe"
  if not defined PHPBIN if exist "D:\xampp\php\php.exe" set "PHPBIN=D:\xampp\php\php.exe"
  if not defined PHPBIN set "PHPBIN=php"
)
set "COMPOSERBIN=composer"
where composer >nul 2>&1
if %errorlevel% neq 0 (
  REM Busca composer.bat junto al php detectado o en la app
  for %%I in ("%PHPBIN%") do set "PHPDIR_TMP=%%~dpI"
  if exist "!PHPDIR_TMP!composer.bat" (
    set "COMPOSERBIN=!PHPDIR_TMP!composer.bat"
  ) else if exist "%APP_BACKEND%\.tools\composer.bat" (
    set "COMPOSERBIN=%APP_BACKEND%\.tools\composer.bat"
  ) else if exist "C:\xampp\php\composer.bat" (
    set "COMPOSERBIN=C:\xampp\php\composer.bat"
  ) else (
    echo [AVISO] Composer no encontrado. Instalando desde cero...
    call "%APP_BACKEND%\install_composer.bat" /nopause
    REM Re-detecta tras instalar
    where composer >nul 2>&1
    if %errorlevel% equ 0 (
      set "COMPOSERBIN=composer"
    ) else if exist "!PHPDIR_TMP!composer.bat" (
      set "COMPOSERBIN=!PHPDIR_TMP!composer.bat"
    ) else if exist "%APP_BACKEND%\.tools\composer.bat" (
      set "COMPOSERBIN=%APP_BACKEND%\.tools\composer.bat"
    ) else if exist "C:\xampp\php\composer.bat" (
      set "COMPOSERBIN=C:\xampp\php\composer.bat"
    ) else (
      echo [ERROR] No se pudo instalar Composer. Ejecuta install_composer.bat a mano.
    )
  )
)
echo  PHPBIN     : %PHPBIN%
echo  COMPOSERBIN: %COMPOSERBIN%
set "MYSQLBIN=mysql"
where mysql >nul 2>&1 || set "MYSQLBIN=C:\xampp\mysql\bin\mysql.exe"

echo ===============================================
echo  Restaurante XYZ - configurando backend...
echo ===============================================
echo.
"%PHPBIN%" -r "exit(version_compare(PHP_VERSION, '8.2.0', '<') ? 1 : 0);" >nul 2>&1
if %errorlevel% neq 0 (
  echo [AVISO] No se detecta PHP 8.2 o superior.
  echo         Verifica con: "%PHPBIN%" -v
  echo         Agrega tu PHP al PATH o ajusta PHPBIN en este script.
  echo.
)

git rev-parse --git-dir >nul 2>&1
if %errorlevel% neq 0 (
  echo [AVISO] Esto no parece un clon git: se omite el paso de submodulos.
  echo         Clona con: git clone --recursive https://github.com/schaconml/sms-backend.git
  echo.
) else (
  echo [1/4] Inicializando submodulos...
  git submodule update --init --recursive
  if %errorlevel% neq 0 (
    echo [ERROR] No se pudieron descargar los submodulos. Revisa tu conexion.
    pause
    exit /b 1
  )
  echo       Submodulos listos.
  echo.
)

call :servicio sms-auth
call :servicio sms-reservas
call :servicio sms-productos
call :servicio sms-pedidos

echo.
echo [4/4] Bases de datos (MySQL debe estar encendido)...
"%MYSQLBIN%" -u root -e "SELECT VERSION();" >nul 2>&1
if %errorlevel% neq 0 goto :sinmysql
call :basedatos sms-auth
call :basedatos sms-reservas
call :basedatos sms-productos
call :basedatos sms-pedidos
echo       Bases listas (semillas idempotentes: repetir no duplica).
goto :finbd
:sinmysql
echo [AVISO] MySQL no responde con usuario root sin clave.
echo         Enciende MySQL en XAMPP e importa a mano cada
echo         SERVICIO\database\schema.sql desde phpMyAdmin,
echo         o ajusta usuario/clave en cada .env y ejecuta:
echo           mysql -u TU_USUARIO -p NOMBRE_BASE -e "SOURCE SERVICIO/database/schema.sql"
:finbd

echo.
echo ===============================================
echo  Listo. Levanta el backend con start_backend.bat
echo ===============================================
pause
exit /b 0

:servicio
set "NOMBRE=%~1"
echo [2-3/4] %NOMBRE%: .env + vendor...
if not exist "%NOMBRE%\composer.json" (
  echo   [ERROR] Falta %NOMBRE% ^(submodulo vacio^). Ejecuta el paso 1.
  exit /b 0
)
if not exist "%NOMBRE%\.env" (
  copy "%NOMBRE%\.env.example" "%NOMBRE%\.env" >nul
  echo   .env creado.
) else (
  echo   .env ya existe, se conserva.
)
pushd "%NOMBRE%"
call "%COMPOSERBIN%" install --no-interaction
if %errorlevel% neq 0 (
  echo   [ERROR] Composer fallo en %NOMBRE%. Causas comunes:
  echo           - Sin internet o antivirus bloqueando TLS, error SSL o curl 60:
  echo             agrega una excepcion al antivirus o actualiza tu cacert.pem
  echo           - PHP menor a 8.2 o extensiones faltantes: verifica "%PHPBIN%" -v
  echo           - Composer no instalado: instalalo o ajusta COMPOSERBIN arriba
  popd
  exit /b 0
)
if not exist "vendor\autoload.php" (
  echo   [ERROR] No se genero vendor\autoload.php en %NOMBRE%.
  popd
  exit /b 0
)
echo   vendor OK.
popd
exit /b 0

:basedatos
echo   - %~1...
"%MYSQLBIN%" -u root -e "SOURCE %~1/database/schema.sql"
if %errorlevel% neq 0 echo   [AVISO] Revisa %~1, reintenta ese schema a mano.
exit /b 0
