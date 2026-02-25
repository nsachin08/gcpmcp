# Install gcloud SDK on Windows
# Run this in PowerShell as Administrator

Write-Host "Installing Google Cloud SDK..." -ForegroundColor Green

# Check if already installed
if (Get-Command gcloud -ErrorAction SilentlyContinue) {
    Write-Host "gcloud is already installed" -ForegroundColor Yellow
    gcloud --version
    exit 0
}

# Download and install Google Cloud SDK
$downloadUrl = "https://dl.google.com/dl/cloudsdk/channels/rapid/GoogleCloudSDKInstaller.exe"
$installerPath = "$env:TEMP\GoogleCloudSDKInstaller.exe"

Write-Host "Downloading Google Cloud SDK..." -ForegroundColor Cyan
Invoke-WebRequest -Uri $downloadUrl -OutFile $installerPath

Write-Host "Installing..." -ForegroundColor Cyan
& $installerPath

Write-Host "Installation complete!" -ForegroundColor Green
Write-Host "Please restart your terminal and run: gcloud init" -ForegroundColor Yellow

# Cleanup
Remove-Item $installerPath -Force -ErrorAction SilentlyContinue
