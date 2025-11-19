# setup-aws.ps1
# One-time AWS environment setup for Next.js Lambda CI/CD with detailed logging

param(
    [string]$BucketName = "perscholas-chat-deploy",
    [string]$LambdaName = "perscholas-chat",
    [string]$Region     = "us-east-1"
)

# ---------------------------------------------
# [1/8] S3 bucket for deploy artifacts
# ---------------------------------------------
Write-Host "[1/8] Creating S3 bucket $BucketName (ignore error if exists)..."
if ($Region -eq "us-east-1") {
    # us-east-1 does not require a LocationConstraint
    $s3Resp = aws s3api create-bucket `
        --bucket $BucketName `
        --region $Region 2>&1
} else {
    $s3Resp = aws s3api create-bucket `
        --bucket $BucketName `
        --region $Region `
        --create-bucket-configuration LocationConstraint=$Region 2>&1
}
Write-Host $s3Resp
if ($LASTEXITCODE -eq 0) {
    Write-Host "  S3 bucket step complete."
} else {
    Write-Host "  S3 bucket may already exist or an error occurred."
}

# ---------------------------------------------
# [2/8] IAM role for Lambda (trust policy)
# ---------------------------------------------
$roleName = "perscholas-chat-lambda-role"

# IAM trust policy for Lambda
$assumeRolePolicy = @'
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Service": "lambda.amazonaws.com"
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
'@

# Write the trust policy JSON to a temp file to avoid PowerShell/CLI quoting issues
$trustPolicyPath = Join-Path $env:TEMP "lambda-trust-policy.json"
$assumeRolePolicy | Out-File -FilePath $trustPolicyPath -Encoding ascii

Write-Host "[2/8] Creating IAM role $roleName for Lambda (if not exists)..."
$roleResp = aws iam create-role `
  --role-name $roleName `
  --assume-role-policy-document file://$trustPolicyPath `
  --region $Region 2>&1
Write-Host $roleResp

if ($LASTEXITCODE -eq 0) {
    Write-Host "  IAM role create step complete."
} elseif ($roleResp -match "EntityAlreadyExists") {
    Write-Host "  IAM role already exists, continuing."
} else {
    Write-Host "  ERROR: IAM role create FAILED. Aborting."
    exit 1
}

# ---------------------------------------------
# [3/8] Wait for IAM role propagation
# ---------------------------------------------
Write-Host "[3/8] Waiting for IAM role to exist (up to 30s)..."
$roleExists = $false
for ($i = 0; $i -lt 15; $i++) {
    $null = aws iam get-role --role-name $roleName --region $Region 2>&1
    if ($LASTEXITCODE -eq 0) {
        $roleExists = $true
        break
    }
    Start-Sleep -Seconds 2
}
if ($roleExists) {
    Write-Host "  IAM role found."
} else {
    Write-Host "  ERROR: IAM role $roleName did not propagate in time."
    exit 1
}

# ---------------------------------------------
# [4/8] Attach basic execution policy
# ---------------------------------------------
Write-Host "[4/8] Attaching AWSLambdaBasicExecutionRole policy to $roleName..."
$policyResp = aws iam attach-role-policy `
  --role-name $roleName `
  --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole `
  --region $Region 2>&1
Write-Host $policyResp
if ($LASTEXITCODE -eq 0) {
    Write-Host "  Policy attach step complete."
} else {
    Write-Host "  Policy may already be attached or an error occurred."
}

# ---------------------------------------------
# [5/8] Wait a bit for policy to attach
# ---------------------------------------------
Write-Host "[5/8] Waiting for policy attachment..."
Start-Sleep -Seconds 5

# ---------------------------------------------
# [6/8] Create placeholder Lambda function
# ---------------------------------------------
Write-Host "[6/8] Creating placeholder Lambda function $LambdaName..."

$roleArn = (aws iam get-role --role-name $roleName --region $Region | ConvertFrom-Json).Role.Arn

# Make sure no stale zip exists
$zipPath = Join-Path (Get-Location).Path "placeholder.zip"
if (Test-Path $zipPath) {
    try {
        Remove-Item $zipPath -Force
    } catch {
        Write-Host "  placeholder.zip is locked. Please close anything using it (Explorer preview, zip tool, AV) and try again."
        Write-Host "  Error: $_"
        exit 1
    }
}

try {
    Add-Type -AssemblyName System.IO.Compression.FileSystem

    # Create a minimal temp folder for the placeholder Lambda package
    $tmpFolder = Join-Path $env:TEMP "lambda-placeholder"
    if (Test-Path $tmpFolder) {
        Remove-Item $tmpFolder -Recurse -Force
    }
    New-Item -ItemType Directory -Path $tmpFolder | Out-Null

    $handlerCode = @'
exports.handler = async (event) => {
  return {
    statusCode: 200,
    body: "Placeholder Lambda for deployment pipeline."
  };
};
'@
    $handlerPath = Join-Path $tmpFolder "index.js"
    Set-Content -Path $handlerPath -Value $handlerCode -Encoding utf8

    [IO.Compression.ZipFile]::CreateFromDirectory($tmpFolder, $zipPath)
} catch {
    Write-Host "  Could not create placeholder.zip: $_"
    exit 1
}

$lambdaResp = aws lambda create-function `
  --function-name $LambdaName `
  --runtime nodejs18.x `
  --role $roleArn `
  --handler index.handler `
  --zip-file fileb://$zipPath `
  --region $Region 2>&1

Write-Host $lambdaResp
if ($LASTEXITCODE -eq 0) {
    Write-Host "  Lambda function create step complete."
} else {
    Write-Host "  Lambda may already exist or an error occurred."
}

# ---------------------------------------------
# [7/8] --- CodePipeline setup ---
# ---------------------------------------------
$pipelineName        = "perscholas-chat-pipeline"
$artifactStoreBucket = $BucketName
$lambdaFunctionName  = $LambdaName
$region              = $Region

# Create / ensure a service role for CodePipeline
Write-Host "[7/8] Ensuring CodePipeline IAM service role exists..."

$accountId = (aws sts get-caller-identity --query Account --output text --region $Region)

$pipelineRoleName = "perscholas-chat-codepipeline-role"
$pipelineRoleArn  = "arn:aws:iam::$accountId:role/$pipelineRoleName"

# Trust policy for CodePipeline service role
$cpAssumeRolePolicy = @'
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Service": "codepipeline.amazonaws.com"
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
'@

$cpTrustPolicyPath = Join-Path $env:TEMP "codepipeline-trust-policy.json"
$cpAssumeRolePolicy | Out-File -FilePath $cpTrustPolicyPath -Encoding ascii

$cpRoleResp = aws iam create-role `
  --role-name $pipelineRoleName `
  --assume-role-policy-document file://$cpTrustPolicyPath `
  --region $Region 2>&1

Write-Host $cpRoleResp
if ($LASTEXITCODE -eq 0) {
    Write-Host "  CodePipeline service role created."
} elseif ($cpRoleResp -match "EntityAlreadyExists") {
    Write-Host "  CodePipeline service role already exists, continuing."
} else {
    Write-Host "  ERROR: CodePipeline service role create FAILED. Aborting."
    exit 1
}

# Attach a basic AWS managed policy for CodePipeline (lab / sandbox use)
$cpPolicyResp = aws iam attach-role-policy `
  --role-name $pipelineRoleName `
  --policy-arn arn:aws:iam::aws:policy/AWSCodePipeline_FullAccess `
  --region $Region 2>&1

Write-Host $cpPolicyResp
if ($LASTEXITCODE -eq 0) {
    Write-Host "  CodePipeline policy attach step complete."
} else {
    Write-Host "  CodePipeline policy may already be attached or an error occurred."
}

# Give IAM a moment to propagate
Start-Sleep -Seconds 5

# Build the CodePipeline definition as a PowerShell object, then JSON
$pipelineDefinition = @{
    pipeline = @{
        name    = $pipelineName
        roleArn = $pipelineRoleArn
        artifactStore = @{
            type     = "S3"
            location = $artifactStoreBucket
        }
        stages = @(
            @{
                name    = "Source"
                actions = @(
                    @{
                        name = "Source"
                        actionTypeId = @{
                            category = "Source"
                            owner    = "AWS"
                            provider = "S3"
                            version  = "1"
                        }
                        outputArtifacts = @(
                            @{ name = "SourceArtifact" }
                        )
                        configuration = @{
                            S3Bucket             = $artifactStoreBucket
                            S3ObjectKey          = "nextjs-lambda.zip"
                            PollForSourceChanges = "true"
                        }
                        runOrder = 1
                    }
                )
            },
            @{
                name    = "Deploy"
                actions = @(
                    @{
                        name = "DeployToLambda"
                        actionTypeId = @{
                            category = "Deploy"
                            owner    = "AWS"
                            provider = "Lambda"
                            version  = "1"
                        }
                        inputArtifacts = @(
                            @{ name = "SourceArtifact" }
                        )
                        configuration = @{
                            FunctionName = $lambdaFunctionName
                        }
                        runOrder = 1
                    }
                )
            }
        )
        version = 1
    }
}

$tempfile     = Join-Path $env:TEMP "pipeline-definition.json"
$pipelineJson = $pipelineDefinition | ConvertTo-Json -Depth 10
$pipelineJson | Set-Content -Encoding UTF8 -Path $tempfile

Write-Host "[8/8] Creating CodePipeline $pipelineName..."
$pipelineResp = aws codepipeline create-pipeline `
  --cli-input-json file://$tempfile `
  --region $Region 2>&1
Write-Host $pipelineResp

if ($LASTEXITCODE -eq 0) {
    Write-Host "  CodePipeline create step complete."
} elseif ($pipelineResp -match "PipelineNameInUseException") {
    Write-Host "  CodePipeline already exists, continuing."
} else {
    Write-Host "  ERROR: CodePipeline create FAILED."
    exit 1
}
