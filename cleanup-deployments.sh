#!/bin/bash

# GKE Multi-Cluster Cleanup Script
# Removes all sample applications deployed by deploy-apps.sh

set -e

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

# Get project ID
PROJECT_ID=$(gcloud config get-value project 2>/dev/null)
if [ -z "$PROJECT_ID" ]; then
    print_error "Could not determine project ID"
    exit 1
fi

CLUSTER_1="autopilot-cluster-1"
CLUSTER_1_REGION="us-central1"
CLUSTER_2="autopilot-cluster-2"
CLUSTER_2_REGION="europe-west2"

# Function to cleanup cluster
cleanup_cluster() {
    local cluster_name=$1
    local region=$2
    
    print_header "Cleaning up $cluster_name"
    
    # Get credentials
    if gcloud container clusters get-credentials "$cluster_name" \
        --region "$region" \
        --project "$PROJECT_ID" 2>/dev/null; then
        print_success "Credentials obtained for $cluster_name"
    else
        print_error "Failed to get credentials for $cluster_name"
        return 1
    fi
    
    # Delete all deployments and services
    print_info "Deleting deployments and services..."
    kubectl delete deployments --all --all-namespaces 2>/dev/null || true
    kubectl delete services --all --all-namespaces 2>/dev/null || true
    
    # Delete namespaces
    print_info "Deleting custom namespaces..."
    kubectl delete namespace wordpress --ignore-not-found 2>/dev/null || true
    kubectl delete namespace monitoring --ignore-not-found 2>/dev/null || true
    
    print_success "$cluster_name cleaned up"
}

# Confirmation
print_header "GKE Multi-Cluster Cleanup"
print_error "WARNING: This will delete all deployments and services!"
echo -e "${YELLOW}Continue? (yes/no)${NC}"
read -r response

if [ "$response" != "yes" ]; then
    print_info "Cleanup cancelled"
    exit 0
fi

# Cleanup both clusters
cleanup_cluster "$CLUSTER_1" "$CLUSTER_1_REGION"
echo ""
cleanup_cluster "$CLUSTER_2" "$CLUSTER_2_REGION"

print_header "Cleanup Complete!"
print_success "All deployments and services have been removed"
