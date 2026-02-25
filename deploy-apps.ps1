# GKE Multi-Cluster Deployment Script (PowerShell)
# Deploys sample applications to both GKE clusters

param(
    [string]$ProjectId = ""
)

# Configuration
$CLUSTER_1 = "autopilot-cluster-1"
$CLUSTER_1_REGION = "us-central1"
$CLUSTER_2 = "autopilot-cluster-2"
$CLUSTER_2_REGION = "europe-west2"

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

# Check if gcloud is installed
try {
    $null = Get-Command gcloud -ErrorAction Stop
} catch {
    Write-Host "✗ gcloud CLI is not installed. Please run setup-gcloud.ps1 first" -ForegroundColor Red
    exit 1
}

# Check if kubectl is installed
try {
    $null = Get-Command kubectl -ErrorAction Stop
} catch {
    Write-Host "✗ kubectl is not installed. Please install it." -ForegroundColor Red
    exit 1
}

# Get Project ID if not provided
if ([string]::IsNullOrEmpty($ProjectId)) {
    $ProjectId = (gcloud config get-value project 2>$null)
    if ([string]::IsNullOrEmpty($ProjectId)) {
        Write-Host "✗ Could not determine project ID. Please provide it as argument." -ForegroundColor Red
        Write-Host "Usage: .\deploy-apps.ps1 -ProjectId '<PROJECT_ID>'"
        exit 1
    }
}

Write-Header "GKE Multi-Cluster Deployment"
Write-Info "Project ID: $ProjectId"
Write-Info "Cluster 1: $CLUSTER_1 ($CLUSTER_1_REGION)"
Write-Info "Cluster 2: $CLUSTER_2 ($CLUSTER_2_REGION)"

# Function to setup cluster credentials
function Setup-Cluster {
    param(
        [string]$ClusterName,
        [string]$Region
    )
    
    Write-Header "Setting up credentials for $ClusterName"
    
    try {
        gcloud container clusters get-credentials $ClusterName `
            --region $Region `
            --project $ProjectId 2>$null
        
        Write-Success "Credentials obtained for $ClusterName"
    } catch {
        Write-Host "✗ Failed to get credentials for $ClusterName" -ForegroundColor Red
        return $false
    }
    
    $context = (kubectl config current-context 2>$null)
    Write-Info "Current context: $context"
    return $true
}

# Function to deploy to a cluster
function Deploy-Cluster {
    param(
        [string]$ClusterName,
        [string]$Region
    )
    
    Write-Header "Deploying applications to $ClusterName"
    
    # Deploy Nginx (reduced replicas to avoid scaling issues)
    Write-Info "Deploying Nginx..."
    kubectl create deployment nginx-app --image=nginx:latest --replicas=2 --dry-run=client -o yaml | kubectl apply -f -
    kubectl expose deployment nginx-app --type=LoadBalancer --port=80 --target-port=80 --dry-run=client -o yaml | kubectl apply -f -
    Write-Success "Nginx deployed (2 replicas)"
    
    # Create namespace for WordPress
    Write-Info "Creating wordpress namespace..."
    kubectl create namespace wordpress --dry-run=client -o yaml | kubectl apply -f -
    
    # Deploy MySQL
    Write-Info "Deploying MySQL..."
    kubectl create deployment mysql --image=mysql:8.0 `
        --env="MYSQL_ROOT_PASSWORD=rootpassword" `
        -n wordpress --replicas=1 --dry-run=client -o yaml | kubectl apply -f -
    kubectl expose deployment mysql --port=3306 --target-port=3306 -n wordpress --dry-run=client -o yaml | kubectl apply -f -
    Write-Success "MySQL deployed"
    
    # Deploy WordPress (reduced replicas)
    Write-Info "Deploying WordPress..."
    kubectl create deployment wordpress --image=wordpress:latest `
        --env="WORDPRESS_DB_HOST=mysql" `
        --env="WORDPRESS_DB_PASSWORD=rootpassword" `
        -n wordpress --replicas=1 --dry-run=client -o yaml | kubectl apply -f -
    kubectl expose deployment wordpress --type=LoadBalancer --port=80 --target-port=80 -n wordpress --dry-run=client -o yaml | kubectl apply -f -
    Write-Success "WordPress deployed (1 replica)"
    
    # Create monitoring namespace
    Write-Info "Creating monitoring namespace..."
    kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
    
    # Deploy Prometheus
    Write-Info "Deploying Prometheus..."
    kubectl create deployment prometheus --image=prom/prometheus:latest `
        -n monitoring --replicas=1 --dry-run=client -o yaml | kubectl apply -f -
    kubectl expose deployment prometheus --type=LoadBalancer --port=9090 --target-port=9090 -n monitoring --dry-run=client -o yaml | kubectl apply -f -
    Write-Success "Prometheus deployed"
    
    # Deploy Grafana
    Write-Info "Deploying Grafana..."
    kubectl create deployment grafana --image=grafana/grafana:latest `
        -n monitoring --replicas=1 --dry-run=client -o yaml | kubectl apply -f -
    kubectl expose deployment grafana --type=LoadBalancer --port=3000 --target-port=3000 -n monitoring --dry-run=client -o yaml | kubectl apply -f -
    Write-Success "Grafana deployed"
    
    Start-Sleep -Seconds 10
    
    # Show deployment status
    Write-Header "Deployment Status for $ClusterName"
    Write-Info "Deployments:"
    kubectl get deployments --all-namespaces
    
    Write-Info "`nServices:"
    kubectl get services --all-namespaces
    
    Write-Info "`nPods:"
    kubectl get pods --all-namespaces
}

# Main execution
Write-Header "Starting Deployment Process"

# Deploy to Cluster 1
if (Setup-Cluster $CLUSTER_1 $CLUSTER_1_REGION) {
    Deploy-Cluster $CLUSTER_1 $CLUSTER_1_REGION
} else {
    Write-Host "✗ Failed to setup $CLUSTER_1" -ForegroundColor Red
}

Write-Host ""

# Deploy to Cluster 2
if (Setup-Cluster $CLUSTER_2 $CLUSTER_2_REGION) {
    Deploy-Cluster $CLUSTER_2 $CLUSTER_2_REGION
} else {
    Write-Host "✗ Failed to setup $CLUSTER_2" -ForegroundColor Red
}

Write-Header "Deployment Complete!"
Write-Success "All applications have been deployed to both clusters"
Write-Info "Next steps:"
Write-Host "  1. Wait for pods to be ready: kubectl get pods --all-namespaces -w"
Write-Host "  2. Get LoadBalancer IPs: kubectl get services --all-namespaces"
Write-Host "  3. Test your GCP tools to verify they work correctly"
Write-Host "  4. Run cleanup when done: .\cleanup-deployments.ps1"
