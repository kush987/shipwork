terraform {
  required_version = ">= 1.9"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.13"
    }
    mongodbatlas = {
      source  = "mongodb/mongodbatlas"
      version = "~> 2.21"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }

  # State lives in Azure Storage; the account/container/key come from envs/<env>.backend.hcl.
  backend "azurerm" {}
}

provider "azurerm" {
  features {
    key_vault {
      # Secrets that must survive a down/up (DATA_ENCRYPTION_KEY, …) live in GitHub secrets, not only here,
      # so "down" purges the vault: "up" can then recreate it under the same (derived) name right away.
      purge_soft_delete_on_destroy          = true
      purge_soft_deleted_secrets_on_destroy = true
      recover_soft_deleted_key_vaults       = true
      recover_soft_deleted_secrets          = true
    }
  }
  subscription_id     = var.subscription_id
  storage_use_azuread = true
}

# Credentials come from MONGODB_ATLAS_CLIENT_ID / MONGODB_ATLAS_CLIENT_SECRET (an Atlas service account).
# Unused when create_atlas_cluster = false.
provider "mongodbatlas" {}
