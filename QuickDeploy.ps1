# Quick Deploy Script for Azure Red Hat OpenShift
# This script uses the configuration file and main management script for quick deployment

# Import configuration
. .\Config.ps1

# Import the main management script
. .\AzureOpenShiftManager.ps1

Write-Host "Starting Azure Red Hat OpenShift Deployment" -ForegroundColor Cyan
Write-Host "=========================================" -ForegroundColor Cyan

# Step 1: Check prerequisites
Write-Host "`n1. Checking Prerequisites..." -ForegroundColor Yellow
if (-not (Test-Prerequisites)) {
    Write-Error "Prerequisites check failed. Please install required tools."
    exit 1
}

# Step 2: Connect to Azure
Write-Host "`n2. Connecting to Azure..." -ForegroundColor Yellow
Connect-ToAzure -SubscriptionId $Config.SubscriptionId

# Step 3: Create Resource Group
Write-Host "`n3. Creating Resource Group..." -ForegroundColor Yellow
try {
    $rg = az group show --name $Config.DefaultResourceGroup 2>&1
    if ($LASTEXITCODE -ne 0) {
        New-ResourceGroup -ResourceGroupName $Config.DefaultResourceGroup -Location $Config.DefaultLocation
    }
    else {
        Write-Host "Resource group already exists: $($Config.DefaultResourceGroup)" -ForegroundColor Green
    }
}
catch {
    Write-Error "Failed to create or verify resource group: $_"
    exit 1
}

# Step 4: Check if cluster exists
Write-Host "`n4. Checking if cluster exists..." -ForegroundColor Yellow
$clusterExists = $false
try {
    $cluster = az aro show --name $Config.ClusterName --resource-group $Config.DefaultResourceGroup 2>&1
    if ($LASTEXITCODE -eq 0) {
        $clusterExists = $true
        Write-Host "Cluster already exists: $($Config.ClusterName)" -ForegroundColor Green
    }
}
catch {
    Write-Host "Cluster does not exist, will create new one" -ForegroundColor Yellow
}

# Step 5: Create cluster if it doesn't exist
if (-not $clusterExists) {
    Write-Host "`n5. Creating ARO Cluster..." -ForegroundColor Yellow
    Write-Host "⚠️  This will take 30-40 minutes. Please be patient!" -ForegroundColor Red
    
    $confirmation = Read-Host "Do you want to proceed with cluster creation? (y/N)"
    if ($confirmation -eq 'y' -or $confirmation -eq 'Y') {
        try {
            New-AROCluster -ResourceGroupName $Config.DefaultResourceGroup -ClusterName $Config.ClusterName -Location $Config.DefaultLocation -WorkerNodeCount $Config.WorkerNodeCount -WorkerNodeSize $Config.WorkerVMSize -MasterNodeSize $Config.MasterVMSize
        }
        catch {
            Write-Error "Failed to create ARO cluster: $_"
            exit 1
        }
    }
    else {
        Write-Host "Cluster creation cancelled by user" -ForegroundColor Yellow
        exit 0
    }
}

# Step 6: Get cluster credentials
Write-Host "`n6. Getting Cluster Credentials..." -ForegroundColor Yellow
try {
    $credentials = Get-AROClusterCredentials -ResourceGroupName $Config.DefaultResourceGroup -ClusterName $Config.ClusterName
    
    # Save credentials to file
    $credentialFile = ".\cluster-credentials.txt"
    @"
Azure Red Hat OpenShift Cluster Credentials
==========================================
Cluster Name: $($Config.ClusterName)
Resource Group: $($Config.DefaultResourceGroup)
Console URL: $($credentials.ConsoleUrl)
API Server URL: $($credentials.ApiServerUrl)
Username: $($credentials.Username)
Password: $($credentials.Password)

Generated on: $(Get-Date)
"@ | Out-File -FilePath $credentialFile -Encoding UTF8
    
    Write-Host "Credentials saved to: $credentialFile" -ForegroundColor Green
}
catch {
    Write-Error "Failed to get cluster credentials: $_"
}

# Step 7: Test OpenShift connection
Write-Host "`n7. Testing OpenShift Connection..." -ForegroundColor Yellow
try {
    Connect-ToOpenShift -ResourceGroupName $Config.DefaultResourceGroup -ClusterName $Config.ClusterName
}
catch {
    Write-Warning "Failed to connect to OpenShift cluster. You can connect manually using the credentials above."
}

Write-Host "`n✅ Deployment process completed!" -ForegroundColor Green
Write-Host @"

Next Steps:
1. Open the OpenShift console: $($credentials.ConsoleUrl)
2. Login with: $($credentials.Username) / $($credentials.Password)
3. Or use the oc CLI with the commands shown above
4. Start deploying your applications!

Additional commands you can run:
- Get-AROClusterStatus -ResourceGroupName "$($Config.DefaultResourceGroup)" -ClusterName "$($Config.ClusterName)"
- Get-AROClusters -ResourceGroupName "$($Config.DefaultResourceGroup)"
- Connect-ToOpenShift -ResourceGroupName "$($Config.DefaultResourceGroup)" -ClusterName "$($Config.ClusterName)"

"@ -ForegroundColor Cyan
