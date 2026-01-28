#!/usr/bin/env bash

set -euo pipefail

# Configuration - modify these as needed
RESOURCE_GROUP="${RESOURCE_GROUP:-emqx-rg}"
CLUSTER_NAME="${CLUSTER_NAME:-emqx-aks}"
LOCATION="${LOCATION:-eastus}"
NODE_COUNT="${NODE_COUNT:-3}"
NODE_VM_SIZE="${NODE_VM_SIZE:-Standard_D2s_v3}"

echo "Creating AKS cluster with the following configuration:"
echo "  Resource Group: $RESOURCE_GROUP"
echo "  Cluster Name:   $CLUSTER_NAME"
echo "  Location:       $LOCATION"
echo "  Node Count:     $NODE_COUNT"
echo "  Node VM Size:   $NODE_VM_SIZE"
echo ""

# Create resource group if it doesn't exist
echo "Creating resource group '$RESOURCE_GROUP'..."
az group create --name "$RESOURCE_GROUP" --location "$LOCATION"

# Create AKS cluster
echo "Creating AKS cluster '$CLUSTER_NAME'..."
az aks create \
    --resource-group "$RESOURCE_GROUP" \
    --name "$CLUSTER_NAME" \
    --node-count "$NODE_COUNT" \
    --node-vm-size "$NODE_VM_SIZE" \
    --generate-ssh-keys \
    --enable-managed-identity

# Get credentials for kubectl
echo "Configuring kubectl credentials..."
az aks get-credentials --resource-group "$RESOURCE_GROUP" --name "$CLUSTER_NAME" --overwrite-existing

echo ""
echo "AKS cluster '$CLUSTER_NAME' created successfully!"
echo "kubectl is now configured to use the cluster."
kubectl get nodes
