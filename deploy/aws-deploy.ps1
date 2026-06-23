# Provisión + despliegue del backend de TesisGuard en AWS (perfil default), desde Windows.
# Idempotente: se puede re-ejecutar. Sin SSH (administración por SSM).
#   Uso:  powershell -ExecutionPolicy Bypass -File deploy\aws-deploy.ps1

$ErrorActionPreference = 'Continue'
$env:AWS_PROFILE = 'default'
$env:AWS_DEFAULT_REGION = 'us-east-1'

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent $here

$account = (aws sts get-caller-identity --query Account --output text)
$name = 'tesisguard'
$sgName = "$name-sg"
$role = "$name-ec2"
$policy = "$name-backend"
$deployBucket = "$name-deploy-$account"
$textractBucket = "$name-textract-$account"
$instanceType = 't3.small'
$policyArn = "arn:aws:iam::${account}:policy/$policy"

function FileUri([string]$p) { return 'file://' + ($p -replace '\\', '/') }
Write-Host ">> Cuenta $account, region us-east-1"

# --- 1) Política IAM ---------------------------------------------------------
$null = aws iam get-policy --policy-arn $policyArn 2>$null
if ($LASTEXITCODE -ne 0) {
  Write-Host ">> Creando politica IAM $policy"
  $built = Join-Path $here '_iam-built.json'
  (Get-Content (Join-Path $here 'iam-policy.json') -Raw) -replace 'TU_BUCKET_TEXTRACT', $textractBucket |
    Set-Content $built -Encoding ascii
  aws iam create-policy --policy-name $policy --policy-document (FileUri $built) | Out-Null
}

# --- 2) Rol + políticas ------------------------------------------------------
$null = aws iam get-role --role-name $role 2>$null
if ($LASTEXITCODE -ne 0) {
  Write-Host ">> Creando rol $role"
  $trust = Join-Path $here '_trust.json'
  '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}' |
    Set-Content $trust -Encoding ascii
  aws iam create-role --role-name $role --assume-role-policy-document (FileUri $trust) | Out-Null
}
aws iam attach-role-policy --role-name $role --policy-arn $policyArn 2>$null | Out-Null
aws iam attach-role-policy --role-name $role --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore 2>$null | Out-Null
$s3read = Join-Path $here '_s3read.json'
('{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":["s3:GetObject"],"Resource":"arn:aws:s3:::' + $deployBucket + '/*"}]}') |
  Set-Content $s3read -Encoding ascii
aws iam put-role-policy --role-name $role --policy-name "$name-deploy-read" --policy-document (FileUri $s3read) | Out-Null

# --- 3) Instance profile -----------------------------------------------------
$null = aws iam get-instance-profile --instance-profile-name $role 2>$null
if ($LASTEXITCODE -ne 0) {
  Write-Host ">> Creando instance profile $role"
  aws iam create-instance-profile --instance-profile-name $role | Out-Null
  aws iam add-role-to-instance-profile --instance-profile-name $role --role-name $role | Out-Null
  Start-Sleep -Seconds 12  # propagación del instance profile
}

# --- 4) Security group (80/443/8000, sin 22) ---------------------------------
$vpc = (aws ec2 describe-vpcs --filters Name=is-default,Values=true --query 'Vpcs[0].VpcId' --output text)
$sgId = (aws ec2 describe-security-groups --filters "Name=group-name,Values=$sgName" --query 'SecurityGroups[0].GroupId' --output text 2>$null)
if (-not $sgId -or $sgId -eq 'None') {
  Write-Host ">> Creando security group $sgName"
  $sgId = (aws ec2 create-security-group --group-name $sgName --description 'TesisGuard backend' --vpc-id $vpc --query GroupId --output text)
  foreach ($p in 80, 443, 8000) {
    aws ec2 authorize-security-group-ingress --group-id $sgId --protocol tcp --port $p --cidr 0.0.0.0/0 | Out-Null
  }
}
Write-Host ">> SG: $sgId"

# --- 5) Bucket S3 para el bundle --------------------------------------------
$null = aws s3api head-bucket --bucket $deployBucket 2>$null
if ($LASTEXITCODE -ne 0) {
  Write-Host ">> Creando bucket $deployBucket"
  aws s3api create-bucket --bucket $deployBucket | Out-Null
}

# --- 6) Empaquetar y subir el código ----------------------------------------
Write-Host ">> Empaquetando (sin .venv) y subiendo a S3"
$bundle = Join-Path $env:TEMP 'td-bundle.tgz'
tar -czf $bundle -C $root `
  --exclude='GrupalBackedSW/.venv' --exclude='GrupalBackedSW/.git' `
  --exclude='*/__pycache__' --exclude='GrupalBackedSW/.pytest_cache' `
  --exclude='GrupalBackedSW/.mypy_cache' --exclude='GrupalBackedSW/.ruff_cache' `
  --exclude='GrupalBackedSW/media' --exclude='deploy/.env' `
  GrupalBackedSW deploy
aws s3 cp $bundle "s3://$deployBucket/bundle.tgz" | Out-Null

# --- 7) Normaliza el user-data a LF (evita \r en el .env generado) -----------
$udPath = Join-Path $here '_userdata.sh'
$ud = [IO.File]::ReadAllText($udPath) -replace "`r`n", "`n"
[IO.File]::WriteAllText($udPath, $ud)

# --- 8) Lanzar la instancia (reusa si ya hay una con el tag) -----------------
$existing = (aws ec2 describe-instances --filters "Name=tag:Name,Values=$name" "Name=instance-state-name,Values=running,pending,stopped,stopping" --query 'Reservations[0].Instances[0].InstanceId' --output text 2>$null)
if ($existing -and $existing -ne 'None') {
  Write-Host ">> Ya existe la instancia $existing (no se crea otra)."
  $instanceId = $existing
} else {
  $ami = (aws ssm get-parameters --names /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --query 'Parameters[0].Value' --output text)
  Write-Host ">> Lanzando $instanceType (AMI $ami)"
  $instanceId = $null
  for ($i = 1; $i -le 6; $i++) {
    $instanceId = (aws ec2 run-instances --image-id $ami --instance-type $instanceType `
        --iam-instance-profile "Name=$role" --security-group-ids $sgId `
        --block-device-mappings 'DeviceName=/dev/xvda,Ebs={VolumeSize=30,VolumeType=gp3}' `
        --user-data (FileUri $udPath) `
        --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$name}]" `
        --query 'Instances[0].InstanceId' --output text 2>$null)
    if ($LASTEXITCODE -eq 0 -and $instanceId -and $instanceId -ne 'None') { break }
    Write-Host "   intento $i fallo (propagacion IAM); reintento en 10s..."
    Start-Sleep -Seconds 10
  }
}
if (-not $instanceId -or $instanceId -eq 'None') { Write-Host 'ERROR: no se pudo lanzar la instancia'; exit 1 }
Write-Host ">> Instancia: $instanceId"

aws ec2 wait instance-running --instance-ids $instanceId
$ip = (aws ec2 describe-instances --instance-ids $instanceId --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)

Write-Host ''
Write-Host '============================================================'
Write-Host " Instancia: $instanceId    IP publica: $ip"
Write-Host " El build corre dentro (~5-10 min). Prueba luego:"
Write-Host "   http://${ip}:8000/health   ->  {""status"":""ok""}"
Write-Host " Ver el log del despliegue (SSM):"
Write-Host "   aws ssm send-command --instance-ids $instanceId --document-name AWS-RunShellScript --parameters commands='tail -n 60 /var/log/tesisguard-deploy.log' --query Command.CommandId --output text"
Write-Host '============================================================'
