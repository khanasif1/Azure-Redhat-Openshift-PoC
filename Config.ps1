# Azure Red Hat OpenShift Configuration File
# Update these values according to your environment

# Azure Configuration
$Config = @{
    # Azure Subscription Settings
    SubscriptionId = "2c1ed8ef-d1d7-4209-8f4c-9e65861881ec"
    TenantId = "c8e2351c-9d2b-4c8d-8009-7e5d1e3be31c"
    
    # Default Resource Group Settings
    DefaultResourceGroup = "airg"
    DefaultLocation = "Australia East"
    
    # Cluster Configuration
    ClusterName = "aro-poc-cluster"
    
    # Network Configuration
    VNetAddressPrefix = "10.0.0.0/22"
    MasterSubnetPrefix = "10.0.0.0/23"
    WorkerSubnetPrefix = "10.0.2.0/23"
    
    # VM Configuration
    MasterVMSize = "Standard_D8s_v3"
    WorkerVMSize = "Standard_D4s_v3"
    WorkerNodeCount = 3
    
    # OpenShift Configuration
    OpenShiftVersion = "4.12"  # Specify desired version
    PullSecret = ""  # Add your Red Hat pull secret here
    
    # Tags
    Tags = @{
        Environment = "PoC"
        Project = "Azure-RedHat-OpenShift"
        Owner = "DevOps-Team"
        CostCenter = "IT-Infrastructure"
    }
}

# Export configuration
Export-ModuleMember -Variable Config
