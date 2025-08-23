# Sample Application Deployment Script for Azure Red Hat OpenShift
# This script demonstrates how to deploy a simple application to your ARO cluster

param(
    [Parameter(Mandatory = $false)]
    [string]$AppName = "sample-app",
    
    [Parameter(Mandatory = $false)]
    [string]$Namespace = "demo",
    
    [Parameter(Mandatory = $false)]
    [string]$ImageName = "nginx:latest"
)

# Import configuration
. .\Config.ps1

Write-Host "Deploying Sample Application to Azure Red Hat OpenShift" -ForegroundColor Cyan
Write-Host "======================================================" -ForegroundColor Cyan

# Ensure we're connected to the cluster
Write-Host "`nConnecting to OpenShift cluster..." -ForegroundColor Yellow
try {
    # Check if oc is logged in
    $currentUser = oc whoami 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Not logged in to OpenShift. Attempting to connect..." -ForegroundColor Yellow
        . .\AzureOpenShiftManager.ps1
        Connect-ToOpenShift -ResourceGroupName $Config.DefaultResourceGroup -ClusterName $Config.ClusterName
    }
    else {
        Write-Host "Already logged in as: $currentUser" -ForegroundColor Green
    }
}
catch {
    Write-Error "Failed to connect to OpenShift cluster. Please run Connect-ToOpenShift first."
    exit 1
}

# Create namespace if it doesn't exist
Write-Host "`nCreating namespace: $Namespace" -ForegroundColor Yellow
oc new-project $Namespace 2>&1
if ($LASTEXITCODE -ne 0) {
    # Project might already exist, try to switch to it
    oc project $Namespace
    if ($LASTEXITCODE -eq 0) {
        Write-Host "Switched to existing namespace: $Namespace" -ForegroundColor Green
    }
    else {
        Write-Error "Failed to create or switch to namespace: $Namespace"
        exit 1
    }
}

# Deploy the application
Write-Host "`nDeploying application: $AppName" -ForegroundColor Yellow

# Create deployment YAML
$deploymentYaml = @"
apiVersion: apps/v1
kind: Deployment
metadata:
  name: $AppName
  namespace: $Namespace
  labels:
    app: $AppName
spec:
  replicas: 2
  selector:
    matchLabels:
      app: $AppName
  template:
    metadata:
      labels:
        app: $AppName
    spec:
      containers:
      - name: $AppName
        image: $ImageName
        ports:
        - containerPort: 80
        resources:
          requests:
            memory: "64Mi"
            cpu: "50m"
          limits:
            memory: "128Mi"
            cpu: "100m"
---
apiVersion: v1
kind: Service
metadata:
  name: $AppName-service
  namespace: $Namespace
  labels:
    app: $AppName
spec:
  selector:
    app: $AppName
  ports:
  - port: 80
    targetPort: 80
    protocol: TCP
  type: ClusterIP
---
apiVersion: route.openshift.io/v1
kind: Route
metadata:
  name: $AppName-route
  namespace: $Namespace
  labels:
    app: $AppName
spec:
  to:
    kind: Service
    name: $AppName-service
  port:
    targetPort: 80
  tls:
    termination: edge
    insecureEdgeTerminationPolicy: Redirect
"@

# Save YAML to file
$yamlFile = ".\$AppName-deployment.yaml"
$deploymentYaml | Out-File -FilePath $yamlFile -Encoding UTF8

Write-Host "Created deployment file: $yamlFile" -ForegroundColor Green

# Apply the deployment
Write-Host "Applying deployment..." -ForegroundColor Yellow
oc apply -f $yamlFile

if ($LASTEXITCODE -eq 0) {
    Write-Host "✅ Application deployed successfully!" -ForegroundColor Green
    
    # Wait for deployment to be ready
    Write-Host "Waiting for deployment to be ready..." -ForegroundColor Yellow
    oc rollout status deployment/$AppName -n $Namespace --timeout=300s
    
    # Get the route URL
    Write-Host "`nGetting application URL..." -ForegroundColor Yellow
    $routeUrl = oc get route $AppName-route -n $Namespace -o jsonpath='{.spec.host}'
    
    if ($routeUrl) {
        Write-Host "Application is available at: https://$routeUrl" -ForegroundColor Green
        
        # Show deployment status
        Write-Host "`nDeployment Status:" -ForegroundColor Cyan
        oc get pods -n $Namespace -l app=$AppName
        oc get svc -n $Namespace -l app=$AppName
        oc get route -n $Namespace -l app=$AppName
        
        Write-Host @"

✅ Deployment Summary:
- Application Name: $AppName
- Namespace: $Namespace
- Image: $ImageName
- URL: https://$routeUrl
- Replicas: 2

Useful Commands:
- View pods: oc get pods -n $Namespace
- View logs: oc logs -f deployment/$AppName -n $Namespace
- Scale app: oc scale deployment/$AppName --replicas=3 -n $Namespace
- Delete app: oc delete -f $yamlFile

"@ -ForegroundColor Green
    }
    else {
        Write-Warning "Could not retrieve route URL. Check the route manually with: oc get route -n $Namespace"
    }
}
else {
    Write-Error "Failed to deploy application"
    exit 1
}

# Cleanup option
$cleanup = Read-Host "`nDo you want to clean up this deployment? (y/N)"
if ($cleanup -eq 'y' -or $cleanup -eq 'Y') {
    Write-Host "Cleaning up deployment..." -ForegroundColor Yellow
    oc delete -f $yamlFile
    Write-Host "Deployment cleaned up" -ForegroundColor Green
}
