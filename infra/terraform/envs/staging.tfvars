environment = "staging"
# subscription_id comes from TF_VAR_subscription_id; mongo_uri from the GitHub secret MONGO_URI_STAGING.

# Your own MongoDB cluster instead of one Terraform creates in Atlas.
create_atlas_cluster = false
location             = "centralindia"

# Public entry: nginx web app on its free *.azurecontainerapps.io HTTPS address (no Front Door, no NAT).
# Turn on for a custom domain / fixed outbound IP (~$35/month each).
use_front_door     = false
static_outbound_ip = false

atlas_region        = "INDIA_CENTRAL"
atlas_instance_size = "M10"

redis_sku               = "Balanced_B0"
redis_high_availability = false

# Low-cost staging: smallest size (0.25 vCPU / 0.5 GiB), and web/api/runtime scale to zero when idle —
# the first request after ~5 idle minutes waits ~10-20 s while they start. The worker stays at 1:
# it runs schedules, record triggers and queued steps (backend: runsWorker()).
apps = {
  api     = { cpu = 0.25, memory = "0.5Gi", min_replicas = 0, max_replicas = 2, sandbox_threads = 1 }
  runtime = { cpu = 0.25, memory = "0.5Gi", min_replicas = 0, max_replicas = 3, sandbox_threads = 1 }
  worker  = { cpu = 0.25, memory = "0.5Gi", min_replicas = 1, max_replicas = 3, sandbox_threads = 1 }
}

web = { cpu = 0.25, memory = "0.5Gi", min_replicas = 0, max_replicas = 2 }

# Fewer steps at once per worker, to fit 0.5 GiB.
worker_concurrency = 5
event_concurrency  = 10

allow_signup          = true
platform_admin_emails = ["kushalrajak1999@gmail.com"]

# Realtime (centrifugo.tf). Set realtime_tenant to the workspace id after the first owner exists, then apply.
realtime_tenant     = ""
realtime_namespaces = ["orders"]
realtime_replicas   = { min = 1, max = 2 }
