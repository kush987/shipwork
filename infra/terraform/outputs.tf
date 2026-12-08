output "url" {
  description = "Public address of the app (website + /api)."
  value = (var.custom_domain != "" ? "https://${var.custom_domain}"
    : var.use_front_door ? "https://${azurerm_cdn_frontdoor_endpoint.this[0].host_name}"
  : "https://${azurerm_container_app.web[0].ingress[0].fqdn}")
}

# --- Read by the deploy workflow (terraform output -json) -------------------------------------------

output "resource_group" {
  value = azurerm_resource_group.this.name
}

output "acr_name" {
  value = azurerm_container_registry.this.name
}

output "acr_login_server" {
  value = azurerm_container_registry.this.login_server
}

output "image_repository" {
  value = "${var.project}-backend"
  # Ties the output to the registry so it is saved by the registry-only (-target) apply of "up".
  depends_on = [azurerm_container_registry.this]
}

output "container_apps" {
  value = { for k, v in azurerm_container_app.this : k => v.name }
}

# How the website is served: "container" (nginx web app, image <project>-web) or "frontdoor" (storage + Front Door).
output "web_mode" {
  value = var.use_front_door ? "frontdoor" : "container"
}

output "web_image_repository" {
  value = "${var.project}-web"
  # Ties the output to the registry so it is saved by the registry-only (-target) apply of "up".
  depends_on = [azurerm_container_registry.this]
}

output "web_app" {
  value = var.use_front_door ? null : azurerm_container_app.web[0].name
}

output "web_storage_account" {
  value = var.use_front_door ? azurerm_storage_account.web[0].name : null
}

output "frontdoor_profile" {
  value = var.use_front_door ? azurerm_cdn_frontdoor_profile.this[0].name : null
}

output "frontdoor_endpoint" {
  value = var.use_front_door ? azurerm_cdn_frontdoor_endpoint.this[0].name : null
}

# --- Operations ------------------------------------------------------------------------------------

output "key_vault_name" {
  value = azurerm_key_vault.this.name
}

output "outbound_ip" {
  description = "With static_outbound_ip: all backend traffic leaves from this IP (allow-list it on external databases/APIs)."
  value       = var.static_outbound_ip ? azurerm_public_ip.nat[0].ip_address : null
}

output "custom_domain_dns" {
  description = "DNS records to create for the custom domain."
  value = var.custom_domain == "" ? null : {
    cname = { name = var.custom_domain, value = azurerm_cdn_frontdoor_endpoint.this[0].host_name }
    txt   = { name = "_dnsauth.${var.custom_domain}", value = azurerm_cdn_frontdoor_custom_domain.this[0].validation_token }
  }
}

# --- Realtime --------------------------------------------------------------------------------------

output "realtime_url" {
  description = "WebSocket URL for the Centrifugo client SDK (null until realtime_tenant is set)."
  value       = local.realtime_enabled ? "wss://${azurerm_container_app.centrifugo[0].ingress[0].fqdn}/connection/websocket" : null
}

output "realtime_publish_url" {
  description = "URL for workflows' HTTP request step (header X-API-Key = Key Vault secret centrifugo-api-key)."
  value       = local.realtime_enabled ? "https://${azurerm_container_app.centrifugo[0].ingress[0].fqdn}/api/publish" : null
}
