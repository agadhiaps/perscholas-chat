# deploy-nextjs.ps1
param(
    [string]$ProjectPath        = ".",
    [string]$ArtifactBucketName = "perscholas-chat-deploy",
    [string]$Region             = "us-east-1",
    [string]$PipelineName       = "perscholas-chat-pipeline"
)

$ErrorActionPreference = "Stop"

$projectFullPath = (Resolve-Path $ProjectPath).Path
Write-Host "Using project path: $projectFullPath"
Set-Location $projectFullPath

$zipPath = Join-Path $env:TEMP "nextjs-source.zip"
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }

Write-Host "Creating source zip (excluding node_modules, .git, .next)..."
$items = Get-ChildItem -Force | Where-Object {
    $_.Name -notin @("node_modules", ".git", ".next")
}
$items | Compress-Archive -DestinationPath $zipPath

Write-Host "Uploading zip to S3..."
$destKey = "source/nextjs-source.zip"
$destUri = "s3://$ArtifactBucketName/$destKey"
aws s3 cp $zipPath $destUri --region $Region

Write-Host "Starting CodePipeline execution..."
aws codepipeline start-pipeline-execution --name $PipelineName --region $Region | Write-Host
Write-Host "Done."
