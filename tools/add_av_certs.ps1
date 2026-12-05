# Agrega al bundle CA los certificados raiz MITM del antivirus
# (Norton, McAfee, ESET, etc.). Sin esto, PHP/cURL falla con:
#   curl error 60 / unable to get local issuer certificate (20)
# porque el antivirus re-firma el HTTPS con su propia CA.
# Usa la API .NET X509Store: no depende de la unidad Cert: ni del
# modulo Microsoft.PowerShell.Security (roto si PSModulePath es de PS7).
param([string]$Bundle)
if ([string]::IsNullOrWhiteSpace($Bundle)) {
  Write-Output 'Uso: add_av_certs.ps1 "C:\ruta\a\cacert.pem"'
  exit 1
}
$pats = @('Norton','McAfee','ESET','Kaspersky','Avast','AVG','Bitdefender','Web/Mail Shield','SSL/TLS scanning','SSL scanning','TLS scanning','Acronis','Avira','F-Secure','Sophos','Trend Micro','TotalAV','BullGuard','G DATA','Quick Heal','eScan','ZoneAlarm','Comodo','AdGuard')
$added = 0
foreach ($loc in @('CurrentUser','LocalMachine')) {
  $store = New-Object System.Security.Cryptography.X509Certificates.X509Store('Root', $loc)
  try { $store.Open('ReadOnly') } catch { Write-Output ('AVISO: no se pudo abrir store ' + $loc + ': ' + $_.Exception.Message); continue }
  try {
    foreach ($c in $store.Certificates) {
      foreach ($p in $pats) {
        if ($c.Subject -like ('*'+$p+'*')) {
          $b64 = [Convert]::ToBase64String($c.RawData,'InsertLineBreaks')
          $pem = '-----BEGIN CERTIFICATE-----' + [Environment]::NewLine + $b64 + [Environment]::NewLine + '-----END CERTIFICATE-----'
          $cur = ''
          if (Test-Path $Bundle) { $cur = Get-Content $Bundle -Raw -ErrorAction SilentlyContinue }
          if (($cur -notlike ('*'+$c.Thumbprint+'*')) -and ($cur -notlike ('*'+$b64.Substring(0,40)+'*'))) {
            Add-Content $Bundle ([Environment]::NewLine + '# AV MITM [' + $loc + ']: ' + $c.Subject + [Environment]::NewLine + $pem + [Environment]::NewLine)
            $added++
            Write-Output ('AGREGADO: ' + $c.Subject)
          } else {
            Write-Output ('YA-ESTABA: ' + $c.Subject)
          }
          break
        }
      }
    }
  } finally { $store.Close() }
}
Write-Output ('TOTAL-AGREGADOS: ' + $added)
