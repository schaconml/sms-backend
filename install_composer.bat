@echo off
REM ============================================================
REM  Restaurante XYZ - instalar Composer desde cero
REM  Pensado para maquina limpia que SOLO tiene XAMPP.
REM  Uso:
REM    install_composer.bat            (interactivo, con pausa final)
REM    install_composer.bat /nopause   (para CI / evaluacion)
REM  Detecta solo las rutas:
REM    - APP_BACKEND = carpeta donde esta este script (sms-backend)
REM    - APP_ROOT    = padre de sms-backend (restaurante_ms)
REM    - XAMPPROOT   = si la app esta dentro de ...\htdocs\..., se deriva
REM    - PHPBIN      = php del PATH o del XAMPP detectado
REM  Hace:
REM    1) Localiza php.exe (>=8.2)
REM    2) Activa extension=zip en php.ini
REM    3) Descarga cacert.pem nuevo (via PowerShell, no usa PHP/SSL)
REM    4) Agrega al cacert los certificados MITM del antivirus
REM       (Norton, McAfee, ESET, etc. - causa del error curl 60)
REM    5) Descarga composer-stable.phar (via PowerShell)
REM    6) Crea composer.bat junto al .phar
REM    7) Agrega PHP al PATH de usuario (si falta)
REM    8) Verifica con "composer --version" y "diagnose"
REM ============================================================
setlocal EnableDelayedExpansion
cd /d "%~dp0"
REM Sanea PSModulePath: si el .bat se lanza desde pwsh/VSCode/otro harness,
REM hereda rutas de modulos de PS7 que rompen al powershell 5.1 (sin unidad Cert:).
set "PSModulePath=%ProgramFiles%\WindowsPowerShell\Modules;%WINDIR%\System32\WindowsPowerShell\v1.0\Modules"

set "NOPAUSE=0"
if /i "%~1"=="/nopause" set "NOPAUSE=1"
if /i "%~1"=="-nopause" set "NOPAUSE=1"

REM ---------- 0) Rutas de la aplicacion ----------
set "APP_BACKEND=%~dp0"
REM Quita backslash final para mostrar bonito
if "%APP_BACKEND:~-1%"=="\" set "APP_BACKEND=%APP_BACKEND:~0,-1%"
for %%I in ("%APP_BACKEND%\..") do set "APP_ROOT=%%~fI"

echo ===============================================
echo  Instalando Composer desde cero
echo ===============================================
echo  APP_BACKEND : %APP_BACKEND%
echo  APP_ROOT    : %APP_ROOT%
echo.

REM ---------- 1) Localizar php.exe ----------
set "PHPBIN="
where php >nul 2>&1
if %errorlevel% equ 0 (
  for /f "delims=" %%P in ('where php 2^>nul') do (
    if not defined PHPBIN set "PHPBIN=%%P"
  )
  echo [1/7] PHP encontrado en PATH: !PHPBIN!
) else (
  echo [1/7] PHP no esta en PATH, buscando XAMPP...
)

if not defined PHPBIN (
  REM 1a) Si la app esta dentro de ...\htdocs\..., XAMPP esta 2 niveles arriba de htdocs.
  REM     Ej: D:\xampp\htdocs\restaurante_ms\sms-backend -> D:\xampp
  powershell -NoProfile -Command "$p='%APP_BACKEND%'; $i=$p.ToLower().IndexOf('\htdocs\'); if ($i -gt 0) { $xampp=$p.Substring(0,$i); $cand=Join-Path $xampp 'php\php.exe'; if (Test-Path $cand) { Write-Output $cand } }" > "%TEMP%\xyz_php_path.txt" 2>nul
  for /f "usebackq delims=" %%P in ("%TEMP%\xyz_php_path.txt") do set "PHPBIN=%%P"
  if defined PHPBIN echo       Derivado desde htdocs: !PHPBIN!
)
if not defined PHPBIN (
  REM 1b) Misma unidad que la app: X:\xampp\php\php.exe
  if exist "%~d0\xampp\php\php.exe" (
    set "PHPBIN=%~d0\xampp\php\php.exe"
    echo       Encontrado en misma unidad: !PHPBIN!
  )
)
if not defined PHPBIN (
  REM 1c) Ubicaciones comunes
  for %%C in ("C:\xampp\php\php.exe" "D:\xampp\php\php.exe" "E:\xampp\php\php.exe") do (
    if not defined PHPBIN (
      if exist %%C (
        set "PHPBIN=%%~C"
        echo       Encontrado en ubicacion comun: !PHPBIN!
      )
    )
  )
)

if not defined PHPBIN (
  echo [ERROR] No se encontro php.exe.
  echo         Instala XAMPP con PHP 8.2+ o agrega php al PATH.
  echo         Rutas probadas: PATH, htdocs derivado, %~d0\xampp, C:/D:/E:/xampp.
  if "%NOPAUSE%"=="0" pause
  exit /b 1
)

for %%I in ("%PHPBIN%") do set "PHPDIR=%%~dpI"
if "%PHPDIR:~-1%"=="\" set "PHPDIR=%PHPDIR:~0,-1%"
set "PHPINI=%PHPDIR%\php.ini"

echo         PHPDIR : %PHPDIR%
echo         PHPINI : %PHPINI%
"%PHPBIN%" -v | findstr /i "PHP"
"%PHPBIN%" -r "exit(version_compare(PHP_VERSION, '8.2.0', '<') ? 1 : 0);" >nul 2>&1
if %errorlevel% neq 0 (
  echo [ERROR] Se requiere PHP 8.2 o superior. Actualiza XAMPP.
  if "%NOPAUSE%"=="0" pause
  exit /b 1
)
echo.

REM ---------- 2) Activar extension zip ----------
echo [2/7] Verificando extension zip...
call :check_zip
if %errorlevel% equ 0 (
  echo       zip ya activa.
) else (
  call :activa_zip
  if %errorlevel% neq 0 (
    if "%NOPAUSE%"=="0" pause
    exit /b 1
  )
)
echo.
goto :paso3

REM ---------- 3) cacert.pem actualizado ----------
:paso3
echo [3/7] Verificando certificados CA...
set "CACERT=%PHPDIR%\extras\ssl\cacert.pem"
echo       CACERT : %CACERT%
if not exist "%PHPDIR%\extras\ssl" mkdir "%PHPDIR%\extras\ssl" >nul 2>&1
powershell -NoProfile -Command "try { Invoke-WebRequest -Uri 'https://curl.se/ca/cacert.pem' -OutFile '%CACERT%.new' -UseBasicParsing; if ((Get-Item '%CACERT%.new').Length -gt 100000) { Move-Item '%CACERT%.new' '%CACERT%' -Force; Write-Output 'CACERT-OK' } else { Write-Output 'CACERT-SMALL' } } catch { Write-Output ('CACERT-FAIL: ' + $_.Exception.Message) }" > "%TEMP%\xyz_cacert.txt" 2>&1
type "%TEMP%\xyz_cacert.txt"
if not exist "%CACERT%" (
  echo [AVISO] No se pudo descargar cacert.pem. Composer fallara con SSL.
  echo         Revisa internet/antivirus y reintenta.
) else (
  echo       cacert.pem listo.
)
echo.

REM ---------- 4) Certificados MITM del antivirus al bundle ----------
echo [4/7] Agregando certificados del antivirus (Norton/McAfee/ESET...) al bundle...
powershell -NoProfile -ExecutionPolicy Bypass -File "%APP_BACKEND%\tools\add_av_certs.ps1" "%CACERT%"
if %errorlevel% neq 0 echo [AVISO] No se pudieron exportar certs del antivirus. Si hay error 60, desactiva el escaneo SSL del antivirus.
echo.

REM ---------- 5) Apuntar php.ini al bundle ----------
echo [5/7] Apuntando php.ini al bundle...
powershell -NoProfile -Command "$ini='%PHPINI%'; $ca='%CACERT%'; $t=Get-Content $ini -Raw; $t=[regex]::Replace($t, '(?m)^\s*;?\s*curl\.cainfo\s*=.*$', ('curl.cainfo=\"'+$ca+'\"')); if ($t -notmatch 'curl\.cainfo') { $t+=[Environment]::NewLine+'curl.cainfo=\"'+$ca+'\"' }; $t=[regex]::Replace($t, '(?m)^\s*;?\s*openssl\.cafile\s*=.*$', ('openssl.cafile=\"'+$ca+'\"')); if ($t -notmatch 'openssl\.cafile') { $t+=[Environment]::NewLine+'openssl.cafile=\"'+$ca+'\"' }; Set-Content $ini $t -Encoding ASCII; Write-Output 'INI-OK'"
"%PHPBIN%" -i | findstr /i "cainfo cafile"
echo.

REM ---------- 6) Descargar composer.phar ----------
echo [6/7] Descargando Composer...
set "COMPOSERPHAR=%PHPDIR%\composer.phar"
set "COMPOSERBAT=%PHPDIR%\composer.bat"
REM Si PHPDIR no es escribible (sin admin), usa carpeta local de la app
echo test > "%PHPDIR%\.xyz_write_test" 2>nul
if %errorlevel% neq 0 (
  echo       Sin permiso de escritura en %PHPDIR%, usando carpeta local de la app.
  if not exist "%APP_BACKEND%\.tools\" mkdir "%APP_BACKEND%\.tools\" >nul 2>&1
  set "COMPOSERPHAR=%APP_BACKEND%\.tools\composer.phar"
  set "COMPOSERBAT=%APP_BACKEND%\.tools\composer.bat"
) else (
  del "%PHPDIR%\.xyz_write_test" >nul 2>&1
)
echo       PHAR : !COMPOSERPHAR!
echo       BAT  : !COMPOSERBAT!

if exist "!COMPOSERPHAR!" (
  echo       composer.phar ya existe, verificando version...
  "%PHPBIN%" "!COMPOSERPHAR!" --version
  if %errorlevel% neq 0 (
    echo       .phar danado, se descarga de nuevo.
    del "!COMPOSERPHAR!" >nul 2>&1
  )
)
if not exist "!COMPOSERPHAR!" (
  powershell -NoProfile -Command "try { Invoke-WebRequest -Uri 'https://getcomposer.org/composer-stable.phar' -OutFile '!COMPOSERPHAR!' -UseBasicParsing; Write-Output 'DL-OK' } catch { Write-Output ('DL-FAIL: ' + $_.Exception.Message); exit 1 }"
  if %errorlevel% neq 0 (
    echo [ERROR] No se pudo descargar composer-stable.phar. Revisa internet.
    if "%NOPAUSE%"=="0" pause
    exit /b 1
  )
)
REM Crear composer.bat junto al .phar
(
  echo @echo off
  echo "%PHPBIN%" "!COMPOSERPHAR!" %%*
) > "!COMPOSERBAT!"
echo       composer.bat creado.
call "!COMPOSERBAT!" --version
if %errorlevel% neq 0 (
  echo [ERROR] Composer no responde. Revisa PHP y el .phar.
  if "%NOPAUSE%"=="0" pause
  exit /b 1
)
echo.

REM ---------- 7) PATH + verificacion ----------
echo [7/7] Verificando PATH y conexion...
powershell -NoProfile -Command "$p=[Environment]::GetEnvironmentVariable('Path','User'); if ($p -notlike '*%PHPDIR%*') { [Environment]::SetEnvironmentVariable('Path', ($p+';%PHPDIR%'), 'User'); Write-Output 'PATH-AGREGADO (abre terminal nueva)' } else { Write-Output 'PATH-OK' }"
"%PHPBIN%" "!COMPOSERPHAR!" diagnose | findstr /i "Composer version Checking https Checking github disk"
echo.
echo ===============================================
echo  Composer listo.
echo   PHP      : %PHPBIN%
echo   COMPOSER : !COMPOSERBAT!
echo   APP      : %APP_BACKEND%
echo  Siguiente: ejecuta setup_backend.bat
echo ===============================================
if "%NOPAUSE%"=="0" pause
endlocal
exit /b 0

REM ============ Subrutinas (evitan bloques if anidados con pipes) ============

:check_zip
"%PHPBIN%" -r "exit(extension_loaded('zip')?0:1);" >nul 2>&1
exit /b %errorlevel%

:activa_zip
echo       Activando extension=zip en php.ini...
if not exist "%PHPINI%" (
  echo [ERROR] No existe %PHPINI%.
  exit /b 1
)
copy "%PHPINI%" "%PHPDIR%\php.ini.bak_xyz" >nul
powershell -NoProfile -Command "$t=Get-Content '%PHPINI%'; $u=$t -replace ';\s*extension\s*=\s*zip', 'extension=zip'; Set-Content '%PHPINI%' $u -Encoding ASCII"
call :check_zip
if %errorlevel% equ 0 (
  echo       zip activada (respaldo: php.ini.bak_xyz).
  exit /b 0
)
echo extension=zip>> "%PHPINI%"
call :check_zip
if %errorlevel% equ 0 (
  echo       zip activada agregando la linea (respaldo: php.ini.bak_xyz).
  exit /b 0
)
echo [ERROR] No se pudo activar zip. Edita %PHPINI% a mano: extension=zip
exit /b 1
