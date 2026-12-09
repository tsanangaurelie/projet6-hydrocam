# =====================================================
# HydroCam - Script 09 : sauvegarde complète de la base hydrocam
# Structure + données + procédures + triggers, dans un seul fichier .sql.
#
# Utilisation (PowerShell) :
#   .\09_sauvegarde.ps1                      -> demande le mot de passe de hydrocam_admin
#   .\09_sauvegarde.ps1 -Fichier conf.cnf    -> lit l'utilisateur et le mot de passe dans un fichier [client]
#
# --single-transaction : photo cohérente de la base sans bloquer les autres utilisateurs (InnoDB)
# --routines --triggers : inclut les procédures stockées et les triggers
# --no-tablespaces     : évite d'exiger le privilège global PROCESS
# =====================================================
param([string]$Fichier)

$bin     = 'C:\Program Files\MySQL\MySQL Server 8.0\bin'
$dossier = Join-Path $PSScriptRoot '..\sauvegarde'
New-Item -ItemType Directory -Force $dossier | Out-Null
$sortie  = Join-Path $dossier ('hydrocam_{0:yyyyMMdd_HHmm}.sql' -f (Get-Date))

$options = @('--single-transaction', '--routines', '--triggers', '--no-tablespaces',
             '--default-character-set=utf8mb4', "--result-file=$sortie", 'hydrocam')
if ($Fichier) { $options = @("--defaults-extra-file=$Fichier") + $options }
else          { $options = @('-u', 'hydrocam_admin', '-p') + $options }

$debut = Get-Date
& "$bin\mysqldump.exe" @options
if ($LASTEXITCODE -ne 0) { Write-Error 'Échec de la sauvegarde'; exit 1 }

$taille = [math]::Round((Get-Item $sortie).Length / 1MB, 1)
$hash   = (Get-FileHash $sortie -Algorithm SHA256).Hash
"$hash  $(Split-Path $sortie -Leaf)" | Set-Content -Encoding ascii "$sortie.sha256"
"Sauvegarde : $sortie ($taille Mo) en $([int]((Get-Date) - $debut).TotalSeconds) s"
"Empreinte SHA-256 : $hash"

# Restauration (test) - avec le compte root, car les triggers ont root comme DEFINER :
#   1. Workbench > Server > Data Import > "Import from Self-Contained File" = ce fichier
#   2. Default Target Schema : New... -> hydrocam_restore -> Start Import
#   3. Exécuter 09_verification_restauration.sql
