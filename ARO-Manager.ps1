# Azure Red Hat OpenShift - Simple Management Script
# Script to connect to existing ARO cluster, deploy apps, and check status

param(
    [Parameter(Mandatory = $true)]
    [string]$ResourceGroupName,
    
    [Parameter(Mandatory = $true)]
    [string]$ClusterName,
    
    [Parameter(Mandatory = $false)]
    [string]$AppName = "sample-app",
    
    [Parameter(Mandatory = $false)]
    [string]$Namespace = "demo"
)

$ErrorActionPreference = "Stop"

# Function to install OpenShift CLI
function Install-OpenShiftCLI {
    Write-Host "🔧 Installing OpenShift CLI..." -ForegroundColor Cyan
    
    # Check if already installed
    try {
        oc version --client | Out-Null
        Write-Host "✅ OpenShift CLI is already installed" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Host "OpenShift CLI not found. Installing..." -ForegroundColor Yellow
    }
    
    # Try to install using chocolatey first
    try {
        Write-Host "Checking for Chocolatey..." -ForegroundColor Yellow
        choco --version | Out-Null
        Write-Host "Installing OpenShift CLI via Chocolatey..." -ForegroundColor Yellow
        choco install openshift-cli -y
        
        # Verify installation
        oc version --client | Out-Null
        Write-Host "✅ OpenShift CLI installed successfully via Chocolatey" -ForegroundColor Green
        return $true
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
            
            # Refresh PATH and verify installation
            $env:PATH = [Environment]::GetEnvironmentVariable("PATH", "User") + ";" + [Environment]::GetEnvironmentVariable("PATH", "Machine")
            oc version --client | Out-Null
            Write-Host "✅ OpenShift CLI installed successfully" -ForegroundColor Green
            return $true
        }
        catch {
            Write-Error "Failed to install OpenShift CLI automatically. Please install manually:"
            Write-Host "1. Go to https://mirror.openshift.com/pub/openshift-v4/clients/ocp/stable/" -ForegroundColor Cyan
            Write-Host "2. Download 'openshift-client-windows.zip'" -ForegroundColor Cyan
            Write-Host "3. Extract oc.exe to a folder in your PATH" -ForegroundColor Cyan
            Write-Host "4. Or install via Chocolatey: choco install openshift-cli" -ForegroundColor Cyan
            return $false
        }
    }
}

# Function to connect to ARO cluster
function Connect-ToARO {
    param(
        [string]$ResourceGroupName,
        [string]$ClusterName
    )
    
    Write-Host "🔗 Connecting to ARO cluster: $ClusterName" -ForegroundColor Cyan
    
    # Check if Azure CLI is available
    try {
        az --version | Out-Null
    }
    catch {
        Write-Error "Azure CLI is not installed. Please install it first."
        return $false
    }
    
    # Get cluster credentials
    Write-Host "Getting cluster credentials..." -ForegroundColor Yellow
    $credentials = az aro list-credentials --name $ClusterName --resource-group $ResourceGroupName | ConvertFrom-Json
    $clusterInfo = az aro show --name $ClusterName --resource-group $ResourceGroupName | ConvertFrom-Json
    
    if (-not $credentials -or -not $clusterInfo) {
        Write-Error "Failed to get cluster information. Please check cluster name and resource group."
        return $false
    }
    
    # Display cluster information
    Write-Host "✅ Cluster Information:" -ForegroundColor Green
    Write-Host "  Console URL: $($clusterInfo.consoleProfile.url)" -ForegroundColor White
    Write-Host "  API Server: $($clusterInfo.apiserverProfile.url)" -ForegroundColor White
    Write-Host "  Username: $($credentials.kubeadminUsername)" -ForegroundColor White
    Write-Host "  Password: $($credentials.kubeadminPassword)" -ForegroundColor White
    
    # Login using oc CLI
    Write-Host "`nLogging into OpenShift..." -ForegroundColor Yellow
    $apiServer = $clusterInfo.apiserverProfile.url
    $username = $credentials.kubeadminUsername
    $password = $credentials.kubeadminPassword
    
    # Check if oc CLI is available
    try {
        oc version --client | Out-Null
        Write-Host "✅ OpenShift CLI found" -ForegroundColor Green
    }
    catch {
        Write-Warning "OpenShift CLI (oc) not found. Attempting to install..."
        if (-not (Install-OpenShiftCLI)) {
            Write-Host "Please download it manually from: $($clusterInfo.consoleProfile.url)" -ForegroundColor Cyan
            return $false
        }
    }
    
    # Login to OpenShift
    oc login $apiServer -u $username -p $password --insecure-skip-tls-verify=true
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "✅ Successfully connected to OpenShift cluster!" -ForegroundColor Green
        
        # Show basic cluster info
        Write-Host "`n📊 Cluster Status:" -ForegroundColor Cyan
        oc get nodes
        return $true
    }
    else {
        Write-Error "Failed to login to OpenShift cluster"
        return $false
    }
}

# Function to deploy sample application
function Deploy-SampleApp {
    param(
        [string]$AppName,
        [string]$Namespace
    )
    
    Write-Host "`n🚀 Deploying sample application: $AppName" -ForegroundColor Cyan
    
    # Create namespace/project
    Write-Host "Creating project: $Namespace" -ForegroundColor Yellow
    oc new-project $Namespace 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        oc project $Namespace
        if ($LASTEXITCODE -eq 0) {
            Write-Host "✅ Using existing project: $Namespace" -ForegroundColor Green
        }
        else {
            Write-Error "Failed to create or access project: $Namespace"
            return $false
        }
    }
    else {
        Write-Host "✅ Created new project: $Namespace" -ForegroundColor Green
    }
    
    # Deploy nginx application
    Write-Host "Deploying nginx application..." -ForegroundColor Yellow
    
    # Create deployment
    oc create deployment $AppName --image=nginx:latest --replicas=2
    
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Failed to create deployment"
        return $false
    }
    
    # Wait for deployment to be ready
    Write-Host "Waiting for deployment to be ready..." -ForegroundColor Yellow
    oc rollout status deployment/$AppName --timeout=300s
    
    # Expose the service
    Write-Host "Exposing the service..." -ForegroundColor Yellow
    oc expose deployment $AppName --port=80 --target-port=80
    oc expose service $AppName
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "✅ Application deployed successfully!" -ForegroundColor Green
        return $true
    }
    else {
        Write-Error "Failed to expose the application"
        return $false
    }
}

# Function to check application status
function Check-Application {
    param(
        [string]$AppName,
        [string]$Namespace
    )
    
    Write-Host "`n🔍 Checking application status..." -ForegroundColor Cyan
    
    # Switch to the namespace
    oc project $Namespace
    
    # Get application URL
    $appUrl = oc get route $AppName -o jsonpath='{.spec.host}' 2>&1
    
    Write-Host "`n📋 Application Status Report:" -ForegroundColor Cyan
    Write-Host "=================================" -ForegroundColor Cyan
    
    # Show pods
    Write-Host "`n🟢 Pods:" -ForegroundColor Green
    oc get pods -l app=$AppName
    
    # Show services
    Write-Host "`n🔗 Services:" -ForegroundColor Green
    oc get svc -l app=$AppName
    
    # Show routes
    Write-Host "`n🌐 Routes:" -ForegroundColor Green
    oc get route $AppName
    
    # Show deployment status
    Write-Host "`n📊 Deployment Status:" -ForegroundColor Green
    oc get deployment $AppName
    
    if ($appUrl -and $appUrl -notlike "*error*") {
        Write-Host "`n🎉 Application is accessible at:" -ForegroundColor Green
        Write-Host "   https://$appUrl" -ForegroundColor Yellow
        
        # Test the application
        Write-Host "`n🧪 Testing application..." -ForegroundColor Cyan
        try {
            $response = Invoke-WebRequest -Uri "https://$appUrl" -UseBasicParsing -TimeoutSec 10
            if ($response.StatusCode -eq 200) {
                Write-Host "✅ Application is responding successfully!" -ForegroundColor Green
            }
            else {
                Write-Warning "Application responded with status code: $($response.StatusCode)"
            }
        }
        catch {
            Write-Warning "Could not test application: $($_.Exception.Message)"
        }
    }
    else {
        Write-Warning "Could not retrieve application URL"
    }
    
    Write-Host "`n📝 Useful Commands:" -ForegroundColor Cyan
    Write-Host "  View logs: oc logs -f deployment/$AppName" -ForegroundColor White
    Write-Host "  Scale app: oc scale deployment/$AppName --replicas=3" -ForegroundColor White
    Write-Host "  Delete app: oc delete all -l app=$AppName" -ForegroundColor White
    Write-Host "  Port forward: oc port-forward deployment/$AppName 8080:80" -ForegroundColor White
}

# Function to cleanup application
function Remove-Application {
    param(
        [string]$AppName,
        [string]$Namespace
    )
    
    $confirmation = Read-Host "`nDo you want to delete the application '$AppName'? (y/N)"
    if ($confirmation -eq 'y' -or $confirmation -eq 'Y') {
        Write-Host "🗑️ Cleaning up application..." -ForegroundColor Yellow
        oc project $Namespace
        oc delete all -l app=$AppName
        Write-Host "✅ Application cleaned up successfully!" -ForegroundColor Green
    }
}

# Main execution
Write-Host "Azure Red Hat OpenShift - Simple Manager" -ForegroundColor Magenta
Write-Host "=======================================" -ForegroundColor Magenta

# Step 1: Connect to cluster
if (Connect-ToARO -ResourceGroupName $ResourceGroupName -ClusterName $ClusterName) {
    
    # Step 2: Deploy application
    if (Deploy-SampleApp -AppName $AppName -Namespace $Namespace) {
        
        # Step 3: Check application
        Check-Application -AppName $AppName -Namespace $Namespace
        
        # Optional cleanup
        Remove-Application -AppName $AppName -Namespace $Namespace
    }
}

Write-Host "`n🎯 Script completed!" -ForegroundColor Green
