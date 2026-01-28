#!/usr/bin/env bash

set -euo pipefail

# Configuration - should match create-aks-cluster.sh
RESOURCE_GROUP="${RESOURCE_GROUP:-emqx-rg}"
CLUSTER_NAME="${CLUSTER_NAME:-emqx-aks}"

echo "This will delete the AKS cluster '$CLUSTER_NAME' and resource group '$RESOURCE_GROUP'."
read -p "Are you sure? (y/N) " -n 1 -r
echo

if [[ $REPLY =~ ^[Yy]$ ]]; then
    echo "Deleting resource group '$RESOURCE_GROUP' (this includes the AKS cluster)..."
    az group delete --name "$RESOURCE_GROUP" --yes --no-wait
    echo "Deletion initiated. The resource group is being deleted in the background."
else
    echo "Aborted."
fi
