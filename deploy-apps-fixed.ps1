# GKE Multi-Cluster Deployment Script (PowerShell)
# Simplified version that works with PowerShell line continuation

param(
    [string]$ProjectId = ""
)

# Configuration
$CLUSTER_1 = "autopilot-cluster-1"
$CLUSTER_1_REGION = "us-central1"
$CLUSTER_2 = "autopilot-cluster-2"
$CLUSTER_2_REGION = "europe-west2"

# Get Project ID if not provided
if ([string]::IsNullOrEmpty($ProjectId)) {
    $ProjectId = (gcloud config get-value project 2>$null)
    if ([string]::IsNullOrEmpty($ProjectId)) {
        Write-Host "Error: Could not determine project ID" -ForegroundColor Red
        Write-Host "Usage: .\deploy-apps-fixed.ps1 -ProjectId 'YOUR_PROJECT_ID'"
        exit 1
    }
}

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "GKE Multi-Cluster Deployment" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan
Write-Host "Project ID: $ProjectId" -ForegroundColor Yellow
Write-Host "Cluster 1: $CLUSTER_1 ($CLUSTER_1_REGION)" -ForegroundColor Yellow
Write-Host "Cluster 2: $CLUSTER_2 ($CLUSTER_2_REGION)`n" -ForegroundColor Yellow

# Function to setup cluster
function Setup-Cluster {
    param([string]$ClusterName, [string]$Region)
    
    Write-Host "`nSetting up credentials for $ClusterName..." -ForegroundColor Cyan
    
    try {
        gcloud container clusters get-credentials $ClusterName --region $Region --project $ProjectId 2>$null
        Write-Host "Credentials obtained" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Host "Failed to get credentials" -ForegroundColor Red
        return $false
    }
}

# Function to deploy apps
function Deploy-Apps {
    param([string]$ClusterName)
    
    Write-Host "`nDeploying applications to $ClusterName..." -ForegroundColor Cyan
    
    # Deploy Nginx (reduced replicas to avoid scaling issues)
    Write-Host "  - Deploying Nginx..." -ForegroundColor White
    kubectl create deployment nginx-app --image=nginx:latest --replicas=2 --dry-run=client -o yaml | kubectl apply -f - 2>$null
    kubectl expose deployment nginx-app --type=LoadBalancer --port=80 --target-port=80 --dry-run=client -o yaml | kubectl apply -f - 2>$null
    Write-Host "    Nginx deployed (2 replicas)" -ForegroundColor Green
    
    # Create wordpress namespace
    Write-Host "  - Creating wordpress namespace..." -ForegroundColor White
    kubectl create namespace wordpress --dry-run=client -o yaml | kubectl apply -f - 2>$null
    
    # Deploy MySQL
    Write-Host "  - Deploying MySQL..." -ForegroundColor White
    kubectl create deployment mysql --image=mysql:8.0 -n wordpress --replicas=1 --dry-run=client -o yaml | kubectl apply -f - 2>$null
    kubectl set env deployment/mysql MYSQL_ROOT_PASSWORD=rootpassword -n wordpress 2>$null
    kubectl expose deployment mysql --port=3306 --target-port=3306 -n wordpress --dry-run=client -o yaml | kubectl apply -f - 2>$null
    Write-Host "    MySQL deployed" -ForegroundColor Green
    
    # Deploy WordPress (reduced replicas)
    Write-Host "  - Deploying WordPress..." -ForegroundColor White
    kubectl create deployment wordpress --image=wordpress:latest -n wordpress --replicas=1 --dry-run=client -o yaml | kubectl apply -f - 2>$null
    kubectl set env deployment/wordpress WORDPRESS_DB_HOST=mysql WORDPRESS_DB_PASSWORD=rootpassword -n wordpress 2>$null
    kubectl expose deployment wordpress --type=LoadBalancer --port=80 --target-port=80 -n wordpress --dry-run=client -o yaml | kubectl apply -f - 2>$null
    Write-Host "    WordPress deployed (1 replica)" -ForegroundColor Green
    
    # Create monitoring namespace
    Write-Host "  - Creating monitoring namespace..." -ForegroundColor White
    kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f - 2>$null
    
    # Deploy Prometheus
    Write-Host "  - Deploying Prometheus..." -ForegroundColor White
    kubectl create deployment prometheus --image=prom/prometheus:latest -n monitoring --replicas=1 --dry-run=client -o yaml | kubectl apply -f - 2>$null
    kubectl expose deployment prometheus --type=LoadBalancer --port=9090 --target-port=9090 -n monitoring --dry-run=client -o yaml | kubectl apply -f - 2>$null
    Write-Host "    Prometheus deployed" -ForegroundColor Green
    
    # Deploy Grafana
    Write-Host "  - Deploying Grafana..." -ForegroundColor White
    kubectl create deployment grafana --image=grafana/grafana:latest -n monitoring --replicas=1 --dry-run=client -o yaml | kubectl apply -f - 2>$null
    kubectl expose deployment grafana --type=LoadBalancer --port=3000 --target-port=3000 -n monitoring --dry-run=client -o yaml | kubectl apply -f - 2>$null
    Write-Host "    Grafana deployed" -ForegroundColor Green
    
    Write-Host "`nDeployment complete for $ClusterName" -ForegroundColor Green
}

# Main execution
Write-Host "Starting deployment..." -ForegroundColor Cyan

# Deploy to Cluster 1
if (Setup-Cluster $CLUSTER_1 $CLUSTER_1_REGION) {
    Deploy-Apps $CLUSTER_1
}
else {
    Write-Host "Failed to setup $CLUSTER_1" -ForegroundColor Red
}

# Deploy to Cluster 2
if (Setup-Cluster $CLUSTER_2 $CLUSTER_2_REGION) {
    Deploy-Apps $CLUSTER_2
}
else {
    Write-Host "Failed to setup $CLUSTER_2" -ForegroundColor Red
}

Write-Host "`n========================================" -ForegroundColor Green
Write-Host "All deployments complete!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Green

Write-Host "`nNext steps:" -ForegroundColor Yellow
Write-Host "  1. Monitor pods: kubectl get pods --all-namespaces -w" -ForegroundColor White
Write-Host "  2. Get service IPs: kubectl get services --all-namespaces" -ForegroundColor White
Write-Host "  3. Test GCP tools after pods are ready" -ForegroundColor White
Write-Host ""
