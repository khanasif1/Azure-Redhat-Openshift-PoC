# Azure Red Hat OpenShift - Simple Manager

This repository contains a simple PowerShell script to connect to an existing Azure Red Hat OpenShift (ARO) cluster, deploy sample applications, and check their status.

## 📋 Prerequisites

Before using this script, ensure you have the following tools installed:

### Required Tools
- **Azure CLI** - [Install Azure CLI](https://docs.microsoft.com/en-us/cli/azure/install-azure-cli)
- **OpenShift CLI (oc)** - Will be automatically installed by the script if not found
- **PowerShell 5.1 or later** - Available on Windows by default
- **Existing ARO Cluster** - This script works with already deployed clusters

### Optional Tools
- **Chocolatey** - For easier OpenShift CLI installation (the script will use this if available)

## 🚀 Quick Start

1. **Clone this repository**
   ```powershell
   git clone https://github.com/khanasif1/Azure-Redhat-Openshift-PoC.git
   cd Azure-Redhat-Openshift-PoC
   ```

2. **Login to Azure**
   ```powershell
   az login
   ```

3. **Run the script with your cluster details**
   ```powershell
   .\ARO-Manager.ps1 -ResourceGroupName "your-rg-name" -ClusterName "your-cluster-name"
   ```

## 📁 Repository Structure

```
├── ARO-Manager.ps1      # Main script for ARO cluster management
├── README.md            # This documentation
└── LICENSE              # MIT License
```

## 🛠️ Script Features

The `ARO-Manager.ps1` script provides these main functions:

### 1. Automatic Tool Installation
- **Install-OpenShiftCLI**: Automatically downloads and installs OpenShift CLI if not found
- Tries Chocolatey first, then falls back to manual download from OpenShift mirror
- Installs to `%LOCALAPPDATA%\Microsoft\WindowsApps` (user PATH)

### 2. Connect to ARO Cluster
- Retrieves cluster credentials from Azure
- Displays cluster information (console URL, API server, credentials)
- Automatically installs OpenShift CLI if not found
- Logs into the cluster using OpenShift CLI (oc)
- Shows cluster node status

### 3. Deploy Sample Application
- Creates a new project/namespace
- Deploys an nginx application with 2 replicas
- Exposes the application via OpenShift route
- Provides HTTPS access to the application

### 4. Check Application Status
- Shows pod status and deployment information
- Displays service and route details
- Tests application accessibility
- Provides useful management commands

## 📖 Usage Examples

### Basic Usage
```powershell
# Connect to cluster and deploy sample app
.\ARO-Manager.ps1 -ResourceGroupName "myRG" -ClusterName "myARO"
```

### Custom Application Name and Namespace
```powershell
# Deploy with custom app name and namespace
.\ARO-Manager.ps1 -ResourceGroupName "myRG" -ClusterName "myARO" -AppName "my-webapp" -Namespace "production"
```

### Install OpenShift CLI Only
```powershell
# Load the script and install OpenShift CLI only
. .\ARO-Manager.ps1
Install-OpenShiftCLI
```

### Script Parameters
- **ResourceGroupName** (Required): Azure resource group containing your ARO cluster
- **ClusterName** (Required): Name of your ARO cluster
- **AppName** (Optional): Name for the sample application (default: "sample-app")
- **Namespace** (Optional): OpenShift project/namespace (default: "demo")

## 🔧 What the Script Does

### Step 1: Connect to ARO Cluster
1. Validates Azure CLI is installed
2. Retrieves cluster credentials using Azure CLI
3. Displays cluster information (URLs, credentials)
4. Logs into OpenShift using the oc CLI
5. Shows cluster node status

### Step 2: Deploy Sample Application
1. Creates a new OpenShift project/namespace
2. Deploys nginx application with 2 replicas
3. Waits for deployment to be ready
4. Exposes the application via service and route
5. Confirms successful deployment

### Step 3: Check Application
1. Shows comprehensive status report:
   - Pod status and health
   - Service configuration
   - Route information
   - Deployment status
2. Tests application accessibility via HTTPS
3. Provides useful management commands
4. Offers optional cleanup

## 📊 Sample Output

```
🔗 Connecting to ARO cluster: my-aro-cluster
Getting cluster credentials...
✅ Cluster Information:
  Console URL: https://console-openshift-console.apps.xyz.eastus.aroapp.io
  API Server: https://api.xyz.eastus.aroapp.io:6443
  Username: kubeadmin
  Password: xxxxx-xxxxx-xxxxx-xxxxx

Logging into OpenShift...
✅ Successfully connected to OpenShift cluster!

📊 Cluster Status:
NAME                           STATUS   ROLES    AGE   VERSION
my-aro-cluster-master-0        Ready    master   2d    v1.25.0
my-aro-cluster-master-1        Ready    master   2d    v1.25.0
my-aro-cluster-master-2        Ready    master   2d    v1.25.0
my-aro-cluster-worker-eastus1  Ready    worker   2d    v1.25.0
my-aro-cluster-worker-eastus2  Ready    worker   2d    v1.25.0
my-aro-cluster-worker-eastus3  Ready    worker   2d    v1.25.0

🚀 Deploying sample application: sample-app
✅ Created new project: demo
Deploying nginx application...
Waiting for deployment to be ready...
✅ Application deployed successfully!

� Checking application status...
📋 Application Status Report:
=================================

🟢 Pods:
NAME                         READY   STATUS    RESTARTS   AGE
sample-app-7d4b7c9f8-abc123  1/1     Running   0          2m
sample-app-7d4b7c9f8-def456  1/1     Running   0          2m

🎉 Application is accessible at:
   https://sample-app-demo.apps.xyz.eastus.aroapp.io
✅ Application is responding successfully!
```

## 🔍 Troubleshooting

### Common Issues:

1. **Azure CLI not found**
   ```powershell
   # Install Azure CLI from: https://aka.ms/installazurecliwindows
   ```

2. **OpenShift CLI not found (Automatic Installation)**
   ```powershell
   # The script will automatically try to install oc CLI using:
   # 1. Chocolatey (if available): choco install openshift-cli -y
   # 2. Manual download from: https://mirror.openshift.com/pub/openshift-v4/clients/ocp/stable/
   
   # If automatic installation fails, install manually:
   choco install openshift-cli
   # OR download from the cluster console
   ```

3. **Authentication issues**
   ```powershell
   # Make sure you're logged into Azure
   az login
   az account show
   ```

4. **Cluster not found**
   ```powershell
   # Verify cluster exists
   az aro list --resource-group "your-rg-name"
   ```

## 📝 Manual OpenShift Commands

After the script connects you to the cluster, you can use these commands directly:

```powershell
# List all projects
oc get projects

# Switch to a project
oc project demo

# View all resources
oc get all

# View application logs
oc logs -f deployment/sample-app

# Scale application
oc scale deployment/sample-app --replicas=3

# Delete application
oc delete all -l app=sample-app

# Port forward for local testing
oc port-forward deployment/sample-app 8080:80
```

## 🚀 Next Steps

After running this script successfully, you can:

1. **Explore the OpenShift Console**
   - Use the console URL provided by the script
   - Login with the kubeadmin credentials

2. **Deploy Your Own Applications**
   - Use `oc new-app` to deploy from source code
   - Use `oc apply -f` to deploy from YAML files

3. **Learn OpenShift Commands**
   - Explore `oc help` for available commands
   - Check out OpenShift documentation

## 📚 Additional Resources

- [Azure Red Hat OpenShift Documentation](https://docs.microsoft.com/en-us/azure/openshift/)
- [OpenShift 4 Documentation](https://docs.openshift.com/container-platform/4.12/)
- [OpenShift CLI Reference](https://docs.openshift.com/container-platform/4.12/cli_reference/openshift_cli/getting-started-cli.html)

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

---

**Note:** This script is designed for existing ARO clusters. If you need to create a new cluster, use the Azure portal or Azure CLI commands.
Azure-Redhat-Openshift-PoC
