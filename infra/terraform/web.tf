# Default public entry (use_front_door = false): one small nginx container app, image built from
# frontend/Dockerfile. At its free https://ca-<project>-<env>-web.<env domain> address it
#   serves the React build (SPA fallback to /index.html), and forwards
#   /api/run/*  -> runtime app   (internal ingress)
#   /api/*      -> api app       (internal ingress)
# so the browser keeps calling a relative /api, exactly as behind Front Door.

resource "azurerm_container_app" "web" {
  count = var.use_front_door ? 0 : 1

  name                         = local.web_app_name
  container_app_environment_id = azurerm_container_app_environment.this.id
  resource_group_name          = azurerm_resource_group.this.name
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"
  tags                         = local.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.apps.id]
  }

  registry {
    server   = azurerm_container_registry.this.login_server
    identity = azurerm_user_assigned_identity.apps.id
  }

  ingress {
    external_enabled = true
    target_port      = 8080
    transport        = "auto"
    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    min_replicas = var.web.min_replicas
    max_replicas = var.web.max_replicas

    container {
      name   = "web"
      image  = "${azurerm_container_registry.this.login_server}/${var.project}-web:${var.image_tag}"
      cpu    = var.web.cpu
      memory = var.web.memory

      # Apps in the same environment reach each other by name (internal ingress, port 80).
      env {
        name  = "API_UPSTREAM"
        value = azurerm_container_app.this["api"].name
      }
      env {
        name  = "RUNTIME_UPSTREAM"
        value = azurerm_container_app.this["runtime"].name
      }

      liveness_probe {
        transport = "HTTP"
        port      = 8080
        path      = "/healthz"
      }
      readiness_probe {
        transport = "HTTP"
        port      = 8080
        path      = "/healthz"
      }
    }

    http_scale_rule {
      name                = "http"
      concurrent_requests = "100"
    }
  }

  lifecycle {
    # GitHub Actions rolls out new images; Terraform must not roll them back.
    ignore_changes = [template[0].container[0].image]
  }

  depends_on = [azurerm_role_assignment.apps_acr_pull]
}
