# Every secret the backend reads lives here; the apps reference them through their managed identity.

resource "azurerm_key_vault" "this" {
  name                       = "kv-${local.flat}"
  location                   = azurerm_resource_group.this.location
  resource_group_name        = azurerm_resource_group.this.name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  # Off: "down" purges the vault so "up" can reuse its name. Values that matter are kept in GitHub secrets.
  purge_protection_enabled   = false
  soft_delete_retention_days = 7
  tags                       = local.tags
}

resource "azurerm_role_assignment" "deployer_kv_officer" {
  for_each             = local.deployers
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = each.value
}

resource "azurerm_role_assignment" "apps_kv_user" {
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.apps.principal_id
}

# --- Secrets ---------------------------------------------------------------------------------------
# DATA_ENCRYPTION_KEY, WEBHOOK_SECRET and OPS_TOKEN come from GitHub secrets (variables.tf), not from
# Terraform's random provider: an environment taken down and up again must get the same values back,
# otherwise data encrypted in MongoDB becomes unreadable and webhook senders / monitoring break.

locals {
  secrets = merge({
    "mongo-uri"           = local.mongo_uri
    "redis-password"      = azurerm_managed_redis.this.default_database[0].primary_access_key
    "data-encryption-key" = var.data_encryption_key
    "webhook-secret"      = var.webhook_secret
    "ops-token"           = var.ops_token
    }, local.has_business_mongo ? { "business-mongo-uri" = local.business_mongo_uri } : {}
  )
  has_business_mongo = var.create_atlas_cluster || var.business_mongo_uri != ""
}

resource "azurerm_key_vault_secret" "this" {
  for_each     = nonsensitive(toset(keys(local.secrets)))
  name         = each.key
  value        = local.secrets[each.key]
  key_vault_id = azurerm_key_vault.this.id

  depends_on = [azurerm_role_assignment.deployer_kv_officer]
}
