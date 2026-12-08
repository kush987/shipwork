environment = "prod"
# subscription_id comes from TF_VAR_subscription_id; mongo_uri from the GitHub secret MONGO_URI_PROD.

# Your own MongoDB cluster instead of one Terraform creates in Atlas.
create_atlas_cluster = false
location             = "centralindia"

# Public entry: nginx web app on its free *.azurecontainerapps.io HTTPS address (no Front Door, no NAT).
# Turn on for a custom domain / fixed outbound IP (~$35/month each).
use_front_door     = false
static_outbound_ip = false

atlas_region        = "INDIA_CENTRAL"
atlas_instance_size = "M30"

redis_sku               = "Balanced_B3"
redis_high_availability = true

apps = {
  api     = { cpu = 0.5, memory = "1Gi", min_replicas = 2, max_replicas = 4, sandbox_threads = 1 }
  runtime = { cpu = 1, memory = "2Gi", min_replicas = 2, max_replicas = 20, sandbox_threads = 2 }
  worker  = { cpu = 1, memory = "2Gi", min_replicas = 2, max_replicas = 20, sandbox_threads = 2 }
}

allow_signup          = false
platform_admin_emails = ["kushalrajak1999@gmail.com"]
custom_domain         = "" # e.g. app.example.com

# Realtime (centrifugo.tf). Set realtime_tenant to the workspace id after the first owner exists, then apply.
realtime_tenant     = ""
realtime_namespaces = ["orders"]
realtime_replicas   = { min = 2, max = 6 }
