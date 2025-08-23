# Azure Red Hat OpenShift Cluster Management Script
# This script provides functions to manage and interact with Azure Red Hat OpenShift clusters

param(
    [Parameter(Mandatory = $false)]
    [string]$SubscriptionId,
    
    [Parameter(Mandatory = $false)]
    [string]$ResourceGroupName,
    
    [Parameter(Mandatory = $false)]
    [string]$ClusterName,
    
    [Parameter(Mandatory = $false)]
    [string]$Location = "East US"
)

# Global variables
$ErrorActionPreference = "Stop"
$VerbosePreference = "Continue"

# Function to check if required tools are installed
function Test-Prerequisites {
    Write-Host "Checking prerequisites..." -ForegroundColor Yellow
    
    # Check Azure CLI
    try {
        $azVersion = az --version 2>&1 | Select-String "azure-cli"
        Write-Host "✓ Azure CLI is installed: $($azVersion.Line)" -ForegroundColor Green
    }
    catch {
        Write-Error "Azure CLI is not installed. Please install it from https://docs.microsoft.com/en-us/cli/azure/install-azure-cli"
        return $false
    }
    
    # Check OpenShift CLI (oc)
    try {
        $ocVersion = oc version --client 2>&1 | Select-String "Client Version"
        Write-Host "✓ OpenShift CLI (oc) is installed: $($ocVersion.Line)" -ForegroundColor Green
    }
    catch {
        Write-Warning "OpenShift CLI (oc) is not installed. Attempting to install..."
        
        # Try to install using chocolatey first
        try {
            Write-Host "Checking for Chocolatey..." -ForegroundColor Yellow
            choco --version | Out-Null
            Write-Host "Installing OpenShift CLI via Chocolatey..." -ForegroundColor Yellow
            choco install openshift-cli -y
            
            # Verify installation
            $ocVersion = oc version --client 2>&1 | Select-String "Client Version"
            Write-Host "✓ OpenShift CLI installed successfully via Chocolatey: $($ocVersion.Line)" -ForegroundColor Green
        }
        catch {
            Write-Host "Chocolatey not found or installation failed. Installing manually..." -ForegroundColor Yellow
            
            # Manual installation
            try {
                $downloadPath = "$env:TEMP\oc.zip"
                $extractPath = "$env:TEMP\oc"
                $installPath = "$env:LOCALAPPDATA\Microsoft\WindowsApps"
                
                # Download latest OpenShift CLI
                Write-Host "Downloading OpenShift CLI..." -ForegroundColor Yellow
                $ocUrl = "https://mirror.openshift.com/pub/openshift-v4/clients/ocp/stable/openshift-client-windows.zip"
                Invoke-WebRequest -Uri $ocUrl -OutFile $downloadPath -UseBasicParsing
                
                # Extract the zip file
                Write-Host "Extracting OpenShift CLI..." -ForegroundColor Yellow
                if (Test-Path $extractPath) { Remove-Item $extractPath -Recurse -Force }
                Expand-Archive -Path $downloadPath -DestinationPath $extractPath -Force
                
                # Copy oc.exe to a location in PATH
                Write-Host "Installing OpenShift CLI to $installPath..." -ForegroundColor Yellow
                Copy-Item "$extractPath\oc.exe" -Destination $installPath -Force
                
                # Cleanup
                Remove-Item $downloadPath -Force
                Remove-Item $extractPath -Recurse -Force
                
                # Verify installation
                $env:PATH = [Environment]::GetEnvironmentVariable("PATH", "User") + ";" + [Environment]::GetEnvironmentVariable("PATH", "Machine")
                $ocVersion = oc version --client 2>&1 | Select-String "Client Version"
                Write-Host "✓ OpenShift CLI installed successfully: $($ocVersion.Line)" -ForegroundColor Green
            }
            catch {
                Write-Warning "Failed to install OpenShift CLI automatically. Please install manually:"
                Write-Host "1. Go to https://mirror.openshift.com/pub/openshift-v4/clients/ocp/stable/" -ForegroundColor Cyan
                Write-Host "2. Download 'openshift-client-windows.zip'" -ForegroundColor Cyan
                Write-Host "3. Extract oc.exe to a folder in your PATH" -ForegroundColor Cyan
                Write-Host "4. Or install via Chocolatey: choco install openshift-cli" -ForegroundColor Cyan
                return $false
            }
        }
    }
    
    return $true
}

# Function to login to Azure
function Connect-ToAzure {
    param(
        [string]$SubscriptionId
    )
    
    Write-Host "Logging into Azure..." -ForegroundColor Yellow
    
    # Check if already logged in
    $currentAccount = az account show 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Not logged in to Azure. Starting login process..." -ForegroundColor Yellow
        az login
    }
    else {
        Write-Host "Already logged in to Azure" -ForegroundColor Green
    }
    
    # Set subscription if provided
    if ($SubscriptionId) {
        Write-Host "Setting subscription to: $SubscriptionId" -ForegroundColor Yellow
        az account set --subscription $SubscriptionId
        if ($LASTEXITCODE -eq 0) {
            Write-Host "✓ Subscription set successfully" -ForegroundColor Green
        }
        else {
            Write-Error "Failed to set subscription"
        }
    }
    
    # Show current subscription
    $currentSub = az account show --query "{name:name, id:id}" -o table
    Write-Host "Current subscription:" -ForegroundColor Cyan
    Write-Host $currentSub
}

# Function to create resource group
function New-ResourceGroup {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ResourceGroupName,
        
        [Parameter(Mandatory = $true)]
        [string]$Location
    )
    
    Write-Host "Creating resource group: $ResourceGroupName in $Location" -ForegroundColor Yellow
    
    $rg = az group create --name $ResourceGroupName --location $Location
    if ($LASTEXITCODE -eq 0) {
        Write-Host "✓ Resource group created successfully" -ForegroundColor Green
        return $rg | ConvertFrom-Json
    }
    else {
        Write-Error "Failed to create resource group"
    }
}

# Function to create Azure Red Hat OpenShift cluster
function New-AROCluster {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ResourceGroupName,
        
        [Parameter(Mandatory = $true)]
        [string]$ClusterName,
        
        [Parameter(Mandatory = $true)]
        [string]$Location,
        
        [Parameter(Mandatory = $false)]
        [int]$WorkerNodeCount = 3,
        
        [Parameter(Mandatory = $false)]
        [string]$WorkerNodeSize = "Standard_D4s_v3",
        
        [Parameter(Mandatory = $false)]
        [string]$MasterNodeSize = "Standard_D8s_v3"
    )
    
    Write-Host "Creating Azure Red Hat OpenShift cluster: $ClusterName" -ForegroundColor Yellow
    Write-Host "This process can take 30-40 minutes..." -ForegroundColor Yellow
    
    # Register required resource providers
    Write-Host "Registering required resource providers..." -ForegroundColor Yellow
    az provider register --namespace Microsoft.RedHatOpenShift --wait
    az provider register --namespace Microsoft.Compute --wait
    az provider register --namespace Microsoft.Storage --wait
    az provider register --namespace Microsoft.Authorization --wait
    
    # Create virtual network
    $vnetName = "$ClusterName-vnet"
    Write-Host "Creating virtual network: $vnetName" -ForegroundColor Yellow
    az network vnet create --resource-group $ResourceGroupName --name $vnetName --address-prefixes 10.0.0.0/22
    
    # Create master subnet
    $masterSubnet = "$ClusterName-master-subnet"
    Write-Host "Creating master subnet: $masterSubnet" -ForegroundColor Yellow
    az network vnet subnet create --resource-group $ResourceGroupName --vnet-name $vnetName --name $masterSubnet --address-prefixes 10.0.0.0/23 --service-endpoints Microsoft.ContainerRegistry
    
    # Create worker subnet
    $workerSubnet = "$ClusterName-worker-subnet"
    Write-Host "Creating worker subnet: $workerSubnet" -ForegroundColor Yellow
    az network vnet subnet create --resource-group $ResourceGroupName --vnet-name $vnetName --name $workerSubnet --address-prefixes 10.0.2.0/23 --service-endpoints Microsoft.ContainerRegistry
    
    # Disable subnet private endpoint policies
    az network vnet subnet update --name $masterSubnet --resource-group $ResourceGroupName --vnet-name $vnetName --disable-private-link-service-network-policies true
    
    # Create the ARO cluster
    Write-Host "Creating ARO cluster (this will take 30-40 minutes)..." -ForegroundColor Yellow
    $cluster = az aro create --resource-group $ResourceGroupName --name $ClusterName --vnet $vnetName --master-subnet $masterSubnet --worker-subnet $workerSubnet --worker-count $WorkerNodeCount --worker-vm-size $WorkerNodeSize --master-vm-size $MasterNodeSize
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "✓ ARO cluster created successfully" -ForegroundColor Green
        return $cluster | ConvertFrom-Json
    }
    else {
        Write-Error "Failed to create ARO cluster"
    }
}

# Function to get cluster credentials
function Get-AROClusterCredentials {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ResourceGroupName,
        
        [Parameter(Mandatory = $true)]
        [string]$ClusterName
    )
    
    Write-Host "Getting cluster credentials for: $ClusterName" -ForegroundColor Yellow
    
    # Get cluster credentials
    $credentials = az aro list-credentials --name $ClusterName --resource-group $ResourceGroupName | ConvertFrom-Json
    
    # Get console URL
    $clusterInfo = az aro show --name $ClusterName --resource-group $ResourceGroupName | ConvertFrom-Json
    
    Write-Host "Cluster Information:" -ForegroundColor Cyan
    Write-Host "Console URL: $($clusterInfo.consoleProfile.url)" -ForegroundColor Green
    Write-Host "API Server URL: $($clusterInfo.apiserverProfile.url)" -ForegroundColor Green
    Write-Host "Kubeadmin Username: $($credentials.kubeadminUsername)" -ForegroundColor Green
    Write-Host "Kubeadmin Password: $($credentials.kubeadminPassword)" -ForegroundColor Green
    
    return @{
        ConsoleUrl = $clusterInfo.consoleProfile.url
        ApiServerUrl = $clusterInfo.apiserverProfile.url
        Username = $credentials.kubeadminUsername
        Password = $credentials.kubeadminPassword
    }
}

# Function to login to OpenShift cluster
function Connect-ToOpenShift {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ResourceGroupName,
        
        [Parameter(Mandatory = $true)]
        [string]$ClusterName
    )
    
    Write-Host "Connecting to OpenShift cluster..." -ForegroundColor Yellow
    
    # Check if oc CLI is available
    try {
        oc version --client | Out-Null
    }
    catch {
        Write-Warning "OpenShift CLI (oc) not found. Attempting to install..."
        if (-not (Test-Prerequisites)) {
            Write-Error "Failed to install OpenShift CLI. Cannot connect to cluster."
            return
        }
    }
    
    # Get cluster info
    $clusterInfo = az aro show --name $ClusterName --resource-group $ResourceGroupName | ConvertFrom-Json
    $credentials = az aro list-credentials --name $ClusterName --resource-group $ResourceGroupName | ConvertFrom-Json
    
    # Login using oc CLI
    $apiServer = $clusterInfo.apiserverProfile.url
    $username = $credentials.kubeadminUsername
    $password = $credentials.kubeadminPassword
    
    Write-Host "Logging into OpenShift at: $apiServer" -ForegroundColor Yellow
    oc login $apiServer -u $username -p $password --insecure-skip-tls-verify=true
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "✓ Successfully logged into OpenShift cluster" -ForegroundColor Green
        
        # Show cluster info
        Write-Host "Cluster Status:" -ForegroundColor Cyan
        oc get nodes
        oc cluster-info
    }
    else {
        Write-Error "Failed to login to OpenShift cluster"
    }
}

# Function to list ARO clusters
function Get-AROClusters {
    param(
        [Parameter(Mandatory = $false)]
        [string]$ResourceGroupName
    )
    
    Write-Host "Listing Azure Red Hat OpenShift clusters..." -ForegroundColor Yellow
    
    if ($ResourceGroupName) {
        $clusters = az aro list --resource-group $ResourceGroupName
    }
    else {
        $clusters = az aro list
    }
    
    if ($clusters) {
        $clusterData = $clusters | ConvertFrom-Json
        Write-Host "Found $($clusterData.Count) ARO cluster(s):" -ForegroundColor Green
        $clusterData | ForEach-Object {
            Write-Host "  Name: $($_.name)" -ForegroundColor Cyan
            Write-Host "  Resource Group: $($_.resourceGroup)" -ForegroundColor Cyan
            Write-Host "  Location: $($_.location)" -ForegroundColor Cyan
            Write-Host "  Provisioning State: $($_.provisioningState)" -ForegroundColor Cyan
            Write-Host "  Console URL: $($_.consoleProfile.url)" -ForegroundColor Cyan
            Write-Host "  ---" -ForegroundColor Gray
        }
        return $clusterData
    }
    else {
        Write-Host "No ARO clusters found" -ForegroundColor Yellow
        return $null
    }
}

# Function to delete ARO cluster
function Remove-AROCluster {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ResourceGroupName,
        
        [Parameter(Mandatory = $true)]
        [string]$ClusterName,
        
        [Parameter(Mandatory = $false)]
        [switch]$Force
    )
    
    if (-not $Force) {
        $confirmation = Read-Host "Are you sure you want to delete the ARO cluster '$ClusterName'? This action cannot be undone. (y/N)"
        if ($confirmation -ne 'y' -and $confirmation -ne 'Y') {
            Write-Host "Operation cancelled" -ForegroundColor Yellow
            return
        }
    }
    
    Write-Host "Deleting ARO cluster: $ClusterName" -ForegroundColor Yellow
    Write-Host "This process can take 15-20 minutes..." -ForegroundColor Yellow
    
    az aro delete --resource-group $ResourceGroupName --name $ClusterName --yes
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "✓ ARO cluster deleted successfully" -ForegroundColor Green
    }
    else {
        Write-Error "Failed to delete ARO cluster"
    }
}

# Function to show cluster status
function Get-AROClusterStatus {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ResourceGroupName,
        
        [Parameter(Mandatory = $true)]
        [string]$ClusterName
    )
    
    Write-Host "Getting cluster status for: $ClusterName" -ForegroundColor Yellow
    
    $cluster = az aro show --name $ClusterName --resource-group $ResourceGroupName | ConvertFrom-Json
    
    Write-Host "Cluster Status Report:" -ForegroundColor Cyan
    Write-Host "  Name: $($cluster.name)" -ForegroundColor White
    Write-Host "  Resource Group: $($cluster.resourceGroup)" -ForegroundColor White
    Write-Host "  Location: $($cluster.location)" -ForegroundColor White
    Write-Host "  Provisioning State: $($cluster.provisioningState)" -ForegroundColor White
    Write-Host "  OpenShift Version: $($cluster.clusterProfile.version)" -ForegroundColor White
    Write-Host "  Console URL: $($cluster.consoleProfile.url)" -ForegroundColor White
    Write-Host "  API Server URL: $($cluster.apiserverProfile.url)" -ForegroundColor White
    Write-Host "  Master VM Size: $($cluster.masterProfile.vmSize)" -ForegroundColor White
    Write-Host "  Worker VM Size: $($cluster.workerProfiles[0].vmSize)" -ForegroundColor White
    Write-Host "  Worker Count: $($cluster.workerProfiles[0].count)" -ForegroundColor White
    
    return $cluster
}

# Function to show help
function Show-Help {
    Write-Host @"
Azure Red Hat OpenShift Cluster Management Script
================================================

Usage Examples:
  .\AzureOpenShiftManager.ps1 -SubscriptionId "your-sub-id" -ResourceGroupName "myRG" -ClusterName "myCluster"

Available Functions:
  Test-Prerequisites           - Check if required tools are installed
  Connect-ToAzure             - Login to Azure and set subscription
  New-ResourceGroup           - Create a new resource group
  New-AROCluster             - Create a new ARO cluster
  Get-AROClusterCredentials  - Get cluster login credentials
  Connect-ToOpenShift        - Login to OpenShift cluster using oc CLI
  Get-AROClusters            - List all ARO clusters
  Remove-AROCluster          - Delete an ARO cluster
  Get-AROClusterStatus       - Show detailed cluster status
  Show-Help                  - Show this help message

Quick Start:
1. Run: Test-Prerequisites
2. Run: Connect-ToAzure -SubscriptionId "your-subscription-id"
3. Run: New-ResourceGroup -ResourceGroupName "myRG" -Location "East US"
4. Run: New-AROCluster -ResourceGroupName "myRG" -ClusterName "myCluster" -Location "East US"
5. Run: Get-AROClusterCredentials -ResourceGroupName "myRG" -ClusterName "myCluster"
6. Run: Connect-ToOpenShift -ResourceGroupName "myRG" -ClusterName "myCluster"

"@ -ForegroundColor Green
}

# Main execution logic
if ($PSBoundParameters.Count -eq 0) {
    Show-Help
}
else {
    # Check prerequisites first
    if (Test-Prerequisites) {
        # Connect to Azure
        Connect-ToAzure -SubscriptionId $SubscriptionId
        
        # If resource group name is provided, check if it exists or create it
        if ($ResourceGroupName) {
            $rg = az group show --name $ResourceGroupName 2>&1
            if ($LASTEXITCODE -ne 0) {
                Write-Host "Resource group does not exist. Creating..." -ForegroundColor Yellow
                New-ResourceGroup -ResourceGroupName $ResourceGroupName -Location $Location
            }
            else {
                Write-Host "Resource group exists: $ResourceGroupName" -ForegroundColor Green
            }
        }
        
        # If cluster name is provided, check status
        if ($ClusterName -and $ResourceGroupName) {
            $cluster = az aro show --name $ClusterName --resource-group $ResourceGroupName 2>&1
            if ($LASTEXITCODE -eq 0) {
                Write-Host "Cluster exists. Getting status..." -ForegroundColor Green
                Get-AROClusterStatus -ResourceGroupName $ResourceGroupName -ClusterName $ClusterName
                Get-AROClusterCredentials -ResourceGroupName $ResourceGroupName -ClusterName $ClusterName
            }
            else {
                Write-Host "Cluster does not exist: $ClusterName" -ForegroundColor Yellow
                Write-Host "To create it, run: New-AROCluster -ResourceGroupName '$ResourceGroupName' -ClusterName '$ClusterName' -Location '$Location'"
            }
        }
    }
}

# Export functions for module use
Export-ModuleMember -Function Test-Prerequisites, Connect-ToAzure, New-ResourceGroup, New-AROCluster, Get-AROClusterCredentials, Connect-ToOpenShift, Get-AROClusters, Remove-AROCluster, Get-AROClusterStatus, Show-Help
