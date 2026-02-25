# GKE Multi-Cluster Cleanup Script (PowerShell)
# Removes all sample applications deployed by deploy-apps.ps1

param(
    [string]$ProjectId = ""
)

# Colors function
function Write-Header {
    param([string]$Message)
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host $Message -ForegroundColor Cyan
    Write-Host "========================================`n" -ForegroundColor Cyan
}

function Write-Success {
    param([string]$Message)
    Write-Host "✓ $Message" -ForegroundColor Green
}

function Write-Error-Custom {
    param([string]$Message)
    Write-Host "✗ $Message" -ForegroundColor Red
}

function Write-Info {
    param([string]$Message)
    Write-Host "ℹ $Message" -ForegroundColor Yellow
}

# Configuration
$CLUSTER_1 = "autopilot-cluster-1"
$CLUSTER_1_REGION = "us-central1"
$CLUSTER_2 = "autopilot-cluster-2"
$CLUSTER_2_REGION = "europe-west2"

# Get Project ID if not provided
if ([string]::IsNullOrEmpty($ProjectId)) {
    $ProjectId = (gcloud config get-value project 2>$null)
    if ([string]::IsNullOrEmpty($ProjectId)) {
        Write-Host "✗ Could not determine project ID" -ForegroundColor Red
        exit 1
    }
}

# Function to cleanup cluster
function Cleanup-Cluster {
    param(
        [string]$ClusterName,
        [string]$Region
    )
    
    Write-Header "Cleaning up $ClusterName"
    
    # Get credentials
    try {
        gcloud container clusters get-credentials $ClusterName `
            --region $Region `
            --project $ProjectId 2>$null
        
        Write-Success "Credentials obtained for $ClusterName"
    } catch {
        Write-Host "✗ Failed to get credentials for $ClusterName" -ForegroundColor Red
        return $false
    }
    
    # Delete all deployments and services
    Write-Info "Deleting deployments and services..."
    kubectl delete deployments --all --all-namespaces 2>$null
    kubectl delete services --all --all-namespaces 2>$null
    
    # Delete namespaces
    Write-Info "Deleting custom namespaces..."
    kubectl delete namespace wordpress --ignore-not-found 2>$null
    kubectl delete namespace monitoring --ignore-not-found 2>$null
    
    Write-Success "$ClusterName cleaned up"
    return $true
}

# Confirmation
Write-Header "GKE Multi-Cluster Cleanup"
Write-Host "WARNING: This will delete all deployments and services!" -ForegroundColor Red
$response = Read-Host "Continue? (yes/no)"

if ($response -ne "yes") {
    Write-Info "Cleanup cancelled"
    exit 0
}

# Cleanup both clusters
Cleanup-Cluster $CLUSTER_1 $CLUSTER_1_REGION
Write-Host ""
Cleanup-Cluster $CLUSTER_2 $CLUSTER_2_REGION

Write-Header "Cleanup Complete!"
Write-Success "All deployments and services have been removed"
