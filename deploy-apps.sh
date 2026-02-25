#!/bin/bash

# GKE Multi-Cluster Deployment Script
# Deploys sample applications to both GKE clusters

set -e

# Configuration
PROJECT_ID="${1:-}"
CLUSTER_1="autopilot-cluster-1"
CLUSTER_1_REGION="us-central1"
CLUSTER_2="autopilot-cluster-2"
CLUSTER_2_REGION="europe-west2"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Functions
print_header() {
    echo -e "\n${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}\n"
}

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_info() {
    echo -e "${YELLOW}ℹ $1${NC}"
}

# Check if gcloud is installed
if ! command -v gcloud &> /dev/null; then
    print_error "gcloud CLI is not installed. Please install it first."
    echo "Visit: https://cloud.google.com/sdk/docs/install"
    exit 1
fi

# Check if kubectl is installed
if ! command -v kubectl &> /dev/null; then
    print_error "kubectl is not installed. Please install it."
    exit 1
fi

# Get Project ID if not provided
if [ -z "$PROJECT_ID" ]; then
    PROJECT_ID=$(gcloud config get-value project 2>/dev/null)
    if [ -z "$PROJECT_ID" ]; then
        print_error "Could not determine project ID. Please provide it as argument."
        echo "Usage: $0 <PROJECT_ID>"
        exit 1
    fi
fi

print_header "GKE Multi-Cluster Deployment"
print_info "Project ID: $PROJECT_ID"
print_info "Cluster 1: $CLUSTER_1 ($CLUSTER_1_REGION)"
print_info "Cluster 2: $CLUSTER_2 ($CLUSTER_2_REGION)"

# Function to setup cluster credentials
setup_cluster() {
    local cluster_name=$1
    local region=$2
    
    print_header "Setting up credentials for $cluster_name"
    
    if gcloud container clusters get-credentials "$cluster_name" \
        --region "$region" \
        --project "$PROJECT_ID" 2>/dev/null; then
        print_success "Credentials obtained for $cluster_name"
    else
        print_error "Failed to get credentials for $cluster_name"
        return 1
    fi
    
    print_info "Current context: $(kubectl config current-context)"
}

# Function to deploy to a cluster
deploy_cluster() {
    local cluster_name=$1
    local region=$2
    
    print_header "Deploying applications to $cluster_name"
    
    # Deploy Nginx (reduced replicas to avoid scaling issues)
    print_info "Deploying Nginx..."
    kubectl create deployment nginx-app --image=nginx:latest --replicas=2 --dry-run=client -o yaml | kubectl apply -f -
    kubectl expose deployment nginx-app --type=LoadBalancer --port=80 --target-port=80 --dry-run=client -o yaml | kubectl apply -f -
    print_success "Nginx deployed (2 replicas)"
    
    # Create namespace for WordPress
    print_info "Creating wordpress namespace..."
    kubectl create namespace wordpress --dry-run=client -o yaml | kubectl apply -f -
    
    # Deploy MySQL
    print_info "Deploying MySQL..."
    kubectl create deployment mysql --image=mysql:8.0 \
        --env="MYSQL_ROOT_PASSWORD=rootpassword" \
        -n wordpress --replicas=1 --dry-run=client -o yaml | kubectl apply -f -
    kubectl expose deployment mysql --port=3306 --target-port=3306 -n wordpress --dry-run=client -o yaml | kubectl apply -f -
    print_success "MySQL deployed"
    
    # Deploy WordPress (reduced replicas)
    print_info "Deploying WordPress..."
    kubectl create deployment wordpress --image=wordpress:latest \
        --env="WORDPRESS_DB_HOST=mysql" \
        --env="WORDPRESS_DB_PASSWORD=rootpassword" \
        -n wordpress --replicas=1 --dry-run=client -o yaml | kubectl apply -f -
    kubectl expose deployment wordpress --type=LoadBalancer --port=80 --target-port=80 -n wordpress --dry-run=client -o yaml | kubectl apply -f -
    print_success "WordPress deployed (1 replica)"
    
    # Create monitoring namespace
    print_info "Creating monitoring namespace..."
    kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
    
    # Deploy Prometheus
    print_info "Deploying Prometheus..."
    kubectl create deployment prometheus --image=prom/prometheus:latest \
        -n monitoring --replicas=1 --dry-run=client -o yaml | kubectl apply -f -
    kubectl expose deployment prometheus --type=LoadBalancer --port=9090 --target-port=9090 -n monitoring --dry-run=client -o yaml | kubectl apply -f -
    print_success "Prometheus deployed"
    
    # Deploy Grafana
    print_info "Deploying Grafana..."
    kubectl create deployment grafana --image=grafana/grafana:latest \
        -n monitoring --replicas=1 --dry-run=client -o yaml | kubectl apply -f -
    kubectl expose deployment grafana --type=LoadBalancer --port=3000 --target-port=3000 -n monitoring --dry-run=client -o yaml | kubectl apply -f -
    print_success "Grafana deployed"
    
    sleep 10
    
    # Show deployment status
    print_header "Deployment Status for $cluster_name"
    print_info "Deployments:"
    kubectl get deployments --all-namespaces
    
    print_info "\nServices:"
    kubectl get services --all-namespaces
    
    print_info "\nPods:"
    kubectl get pods --all-namespaces
}

# Main execution
print_header "Starting Deployment Process"

# Deploy to Cluster 1
if setup_cluster "$CLUSTER_1" "$CLUSTER_1_REGION"; then
    deploy_cluster "$CLUSTER_1" "$CLUSTER_1_REGION"
else
    print_error "Failed to setup $CLUSTER_1"
fi

echo ""

# Deploy to Cluster 2
if setup_cluster "$CLUSTER_2" "$CLUSTER_2_REGION"; then
    deploy_cluster "$CLUSTER_2" "$CLUSTER_2_REGION"
else
    print_error "Failed to setup $CLUSTER_2"
fi

print_header "Deployment Complete!"
print_success "All applications have been deployed to both clusters"
print_info "Next steps:"
echo "  1. Wait for pods to be ready: kubectl get pods --all-namespaces -w"
echo "  2. Get LoadBalancer IPs: kubectl get services --all-namespaces"
echo "  3. Test your GCP tools to verify they work correctly"
echo "  4. Run cleanup when done: bash cleanup-deployments.sh"
