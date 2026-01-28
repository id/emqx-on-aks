# Deploying EMQX on Azure Kubernetes Service (AKS)

This guide walks you through deploying [EMQX](https://www.emqx.io/) on [Azure Kubernetes Service (AKS)](https://learn.microsoft.com/en-us/azure/aks/).

## Prerequisites

- [Azure subscription](https://azure.microsoft.com/en-us/free/)
- [Azure CLI](https://learn.microsoft.com/en-us/cli/azure/install-azure-cli)
- [kubectl](https://kubernetes.io/docs/tasks/tools/)
- [Helm](https://helm.sh/docs/intro/install/)

## Initial Setup (Run Once)

Login to Azure and set your subscription:

```bash
az login
```

List your subscriptions and find the subscription ID:

```bash
az account list --output table
```

Set the subscription you want to use:

```bash
az account set --subscription "<your subscription id>"

# Verify the active subscription
az account show --query "{Name:name, SubscriptionId:id}" --output table
```

Verify if `ContainerService` is enabled on your subscription:

```
az provider list --query "[?namespace=='Microsoft.ContainerService']" --output table
Namespace                   RegistrationState    RegistrationPolicy
--------------------------  -------------------  --------------------
Microsoft.ContainerService  NotRegistered        RegistrationRequired
```

If it's `NotRegistered`, you can enable it via:

```
az provider register --namespace Microsoft.ContainerService
```

## Create AKS Cluster

Use the provided script to create an AKS cluster:

```bash
./create-aks-cluster.sh
```

The script uses these defaults (override via environment variables):

| Variable | Default | Description |
|----------|---------|-------------|
| `RESOURCE_GROUP` | `emqx-rg` | Azure resource group name |
| `CLUSTER_NAME` | `emqx-aks` | AKS cluster name |
| `LOCATION` | `eastus` | Azure region |
| `NODE_COUNT` | `3` | Number of nodes |
| `NODE_VM_SIZE` | `Standard_D4s_v3` | VM size for nodes |

Example with custom values:

```bash
LOCATION=westeurope NODE_COUNT=5 ./create-aks-cluster.sh
```

Or create the cluster manually:

```bash
# Create resource group
az group create --name emqx-rg --location eastus

# Create AKS cluster
az aks create \
    --resource-group emqx-rg \
    --name emqx-aks \
    --node-count 3 \
    --node-vm-size Standard_D4s_v3 \
    --generate-ssh-keys \
    --enable-managed-identity

# Get credentials for kubectl
az aks get-credentials --resource-group emqx-rg --name emqx-aks
```

## Deploy EMQX via EMQX Operator

1. Install EMQX Operator:

```bash
kubectl create namespace emqx
./install-emqx-operator.sh
```

2. Deploy EMQX:

Using `kubectl apply`:

```bash
kubectl apply -f emqx.yaml
kubectl -n emqx wait --for=condition=Ready emqx emqx --timeout=300s
```

**OR** using Helm Chart (if you have one in `charts/emqx-cr`):

```bash
helm upgrade --install emqx charts/emqx-cr --namespace emqx --create-namespace
```

3. Wait for EMQX to get ready and verify it's running:

```bash
kubectl -n emqx get pods
kubectl -n emqx get svc
```

4. Retrieve the external IP address of the EMQX Dashboard:

```bash
kubectl -n emqx get svc emqx-dashboard -o jsonpath='{.status.loadBalancer.ingress[0].ip}'
```

> Note: It may take a few minutes for Azure to provision the Load Balancer and assign an external IP.

Open the Dashboard in your browser at `http://<DASHBOARD_IP>:18083` (default credentials: `admin` / `public`).

## Operational Check

```bash
DASHBOARD_IP=$(kubectl -n emqx get svc emqx-dashboard -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
curl -u admin:public "http://$DASHBOARD_IP:18083/api/v5/status"
```

Expected output:

```
Node emqx@emqx-core-0.emqx-headless.emqx.svc.cluster.local is started
emqx is running
```

## Deploy Test Client (Optional)

If you have an MQTT test client manifest (`mqttx.yaml`):

```bash
kubectl apply -f mqttx.yaml
kubectl -n emqx logs -f deployment/mqttx
```

## Cleanup

Remove EMQX deployment:

```bash
kubectl delete -f emqx.yaml
```

Delete the AKS cluster and resource group:

```bash
./delete-aks-cluster.sh
```

Or manually:

```bash
az group delete --name emqx-rg --yes
```

## Troubleshooting

### Insufficient vCPU Quota

If you get an error like `ErrCode_InsufficientVCPUQuota`, your subscription doesn't have enough vCPU quota in the selected region.

Check your current quota and usage:

```bash
# Check regional vCPU quota (total vCPUs allowed in the region)
az vm list-usage --location swedencentral \
    --query "[?name.value=='cores']" -o table
```

Example output:

```
CurrentValue    Limit    Name
--------------  -------  ----------------------
2               10       Total Regional vCPUs
```

This shows you're using 2 vCPUs out of 10 allowed, so you have 8 available.

```bash
# Check quota for a specific VM family (e.g., Standard DSv3 Family)
az vm list-usage --location swedencentral \
    --query "[?contains(name.value, 'DSv3')]" -o table

# Check all quotas in a region
az vm list-usage --location swedencentral -o table
```

**Option 1: Request a quota increase**

```bash
# Install quota extension if not already installed
az extension add --name quota

# Register the Microsoft.Quota provider (one-time setup)
az provider register --namespace Microsoft.Quota

# Wait for registration to complete (may take a minute)
az provider show --namespace Microsoft.Quota --query registrationState -o tsv

# Get your subscription ID
subscription_id=$(az account show --query id -o tsv)

# Request quota increase (requires approval, may take time)
az quota create \
    --resource-name "standardDSv3Family" \
    --scope "/subscriptions/$subscription_id/providers/Microsoft.Compute/locations/swedencentral" \
    --limit-object value=24 \
    --resource-type "dedicated"
```

> Note: Quota increase requests require approval and may take some time. For faster results, use the Azure Portal.

Request via [Azure Portal](https://portal.azure.com/#view/Microsoft_Azure_Capacity/QuotaMenuBlade/~/myQuotas) (recommended):
1. Go to **Subscriptions** > your subscription > **Usage + quotas**
2. Filter by location and search for "DSv3"
3. Click on the quota and request an increase

**Option 2: Use smaller VMs or fewer nodes**

```bash
# Use 2-vCPU VMs instead of 4-vCPU (Standard_D2s_v3 has 2 vCPUs)
NODE_VM_SIZE=Standard_D2s_v3 ./create-aks-cluster.sh

# Or reduce node count
NODE_COUNT=2 ./create-aks-cluster.sh

# Or try a different region with more available quota
LOCATION=eastus ./create-aks-cluster.sh
```

Common VM sizes and their vCPU counts:

| VM Size | vCPUs | Memory |
|---------|-------|--------|
| `Standard_D2s_v3` | 2 | 8 GB |
| `Standard_D4s_v3` | 4 | 16 GB |
| `Standard_D8s_v3` | 8 | 32 GB |

### Watch Kubernetes Events

```bash
kubectl get events --all-namespaces --watch
```

### Check Pod Status

```bash
kubectl -n emqx get pods -o wide
kubectl -n emqx describe pod <pod-name>
kubectl -n emqx logs <pod-name>
```

### Check EMQX Operator Logs

```bash
kubectl -n emqx logs -l app.kubernetes.io/name=emqx-operator
```

### Access AKS Nodes (for debugging)

```bash
# List nodes
kubectl get nodes -o wide

# Start a debug pod on a specific node
kubectl debug node/<node-name> -it --image=mcr.microsoft.com/cbl-mariner/busybox:2.0
```

### Check LoadBalancer Status

```bash
kubectl -n emqx describe svc emqx-dashboard
kubectl -n emqx describe svc emqx-listeners
```

## Useful Links

- [EMQX Documentation](https://docs.emqx.com/)
- [EMQX Operator Documentation](https://docs.emqx.com/en/emqx-operator/latest/)
- [AKS Documentation](https://learn.microsoft.com/en-us/azure/aks/)
- [AKS Storage Classes](https://learn.microsoft.com/en-us/azure/aks/concepts-storage#storage-classes)
- [AKS Load Balancer](https://learn.microsoft.com/en-us/azure/aks/load-balancer-standard)
