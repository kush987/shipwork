# Deploying ShipFlow on Azure

```
   Default (cheapest)                                   use_front_door = true (custom domain, CDN)
   https://ca-…-web.<env>.azurecontainerapps.io         https://<name>.azurefd.net or your domain
   ca-…-web  (nginx: React build + proxy)               Azure Front Door
     /api/run/*  ──► ca-…-runtime (internal ingress)      /api/run/* ──► ca-…-runtime
     /api/*      ──► ca-…-api     (internal ingress)      /api/*     ──► ca-…-api
     /*          ──► React build in the image             /*         ──► Storage static website

   Container Apps environment (VNet) ── ca-…-worker (BullMQ workers, no ingress, scales on CPU)
        │ private endpoint                 │ outbound: Azure's shared IPs, or one static NAT IP
        ▼                                  ▼   (static_outbound_ip = true, ~$35/month)
   Azure Managed Redis               MongoDB (replica set: transactions + change streams)
   (TLS, NoCluster, NoEviction)

   Key Vault: MONGO_URI, REDIS_PASSWORD, DATA_ENCRYPTION_KEY, WEBHOOK_SECRET, OPS_TOKEN
   (values that must survive down/up come from GitHub secrets)
   ACR: <project>-backend (APP_ROLE picks the plane) and <project>-web (nginx + React build)
```

**Cost switches** (in `envs/<env>.tfvars`, both off by default):

| Switch | Adds | Rough cost/month |
|---|---|---|
| `use_front_door = true` | Front Door + storage website; needed for `custom_domain` | ~$35 + traffic |
| `static_outbound_ip = true` | NAT gateway + static IP, so MongoDB/APIs can allow-list one address | ~$35 |

Without `static_outbound_ip`, the outbound address isn't fixed: allow `0.0.0.0/0` on Atlas (the password
still protects it).

| Path | What |
|---|---|
| `infra/terraform/` | All Azure + Atlas resources; one root, one state per environment |
| `infra/terraform/envs/<env>.tfvars` | Sizing per environment |
| `infra/terraform/envs/<env>.backend.hcl` | Where that environment's state lives |
| `infra/scripts/bootstrap.sh` | One-time: state storage + GitHub OIDC identity |
| `.github/workflows/ci.yml` | PRs: backend typecheck/tests/build, frontend build, Docker build |
| `.github/workflows/deploy.yml` | `main`: CI → staging → (approval) → prod, same image promoted |
| `.github/workflows/terraform.yml` | PRs: plan both envs. `main`: apply staging → (approval) → prod |
| `.github/workflows/environment.yml` | One click: bring an environment **up** from nothing, or take it **down** |

## First-time setup

1. **Bootstrap** (as a subscription Owner): `infra/scripts/bootstrap.sh <subscription-id> <owner/repo>`.
   Commit the updated `envs/*.backend.hcl`.
2. **GitHub variables** (printed by the script): `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`.
   Environments `staging` and `prod` (give `prod` required reviewers).
3. **GitHub secrets, once per environment** (`_STAGING` / `_PROD`). They outlive every down/up, so
   generate them once and **also keep a copy in a password manager** — GitHub can't show them again:
   ```bash
   ENV=STAGING
   gh secret set MONGO_URI_$ENV                       # paste: mongodb+srv://user:pass@host/<db>?retryWrites=true&w=majority
   openssl rand -base64 32 | tee /dev/tty | gh secret set DATA_ENCRYPTION_KEY_$ENV   # copy what it prints
   openssl rand -hex 24    | gh secret set WEBHOOK_SECRET_$ENV
   openssl rand -hex 24    | gh secret set OPS_TOKEN_$ENV
   # only with realtime_tenant set: openssl rand -hex 24 | gh secret set CENTRIFUGO_API_KEY_$ENV
   ```
   (Terraform-managed Atlas instead of your own MongoDB: `create_atlas_cluster = true`, plus `ATLAS_ORG_ID`
   and `MONGODB_ATLAS_CLIENT_ID/SECRET`.)
4. **Bring it up:** Actions → **Environment** → Run: `staging`, `up`. About 40 minutes: registry → image →
   everything else → deploy (frontend, rollout, smoke test).
5. Sign up with an email listed in `platform_admin_emails` (or, with `allow_signup = false`, create the owner):
   ```
   az containerapp exec -n ca-shipflow-staging-api -g rg-shipflow-staging --command \
     "node dist/scripts/create-workspace-owner.js --tenant acme --email you@example.com --password '…'"
   ```

After that, merging to `main` is the whole release process.

**Staging only to start:** prod jobs (Terraform plan/apply, Deploy) are skipped until the repo variable
`PROD_ENABLED` is `true`. To add prod: step 3 with `ENV=PROD`, step 4 with `prod`, then
`gh variable set PROD_ENABLED --body true`.

## Things to know

- **`DATA_ENCRYPTION_KEY_<ENV>` must never change or get lost.** It encrypts workspace DB connection strings
  and auth-provider secrets stored in MongoDB. It lives in GitHub secrets (copied into Key Vault on every up);
  keep a copy in a password manager too.
- **Names are derived, not random** (`local.suffix`): an environment that goes down and up again keeps its
  URL, registry, Key Vault and storage names. The outbound IP is shared/unfixed unless `static_outbound_ip`.
- Terraform state contains secrets: the state storage account allows Entra ID auth only, with versioning.
- Terraform ignores the container image (`ignore_changes`); deploys own it.
- One-off scripts (`data:move-to-workspaces`, `workspace:owner`) run through `az containerapp exec`.
- Custom domain: set `custom_domain`, apply, then create the CNAME + TXT from the `custom_domain_dns` output.

## Realtime (WebSockets) — optional

`terraform/centrifugo.tf` adds a Centrifugo server (`ca-…-centrifugo`) that holds the sockets; your logic stays in
workflows. It's off until `realtime_tenant` is set.

```
browser ══ wss://…/connection/websocket ══► centrifugo ── POST hooks ──► runtime /api/run/<tenant>/ws/{connect,subscribe,rpc}
workflow "HTTP request" step ── POST …/api/publish (X-API-Key) ──► centrifugo ──► browsers
```

1. After the first owner exists, set in `envs/<env>.tfvars`: `realtime_tenant = "<workspace id>"` and
   `realtime_namespaces` (every channel prefix before `:`, e.g. `orders` for `orders:o_123`). Merge → Terraform applies.
2. In the builder (that workspace), create three **POST, JWT-auth** endpoints with *API request* workflows that answer
   in Centrifugo's format through *Return response*:
   - `/ws/connect` → `{"result": {"user": "{{request.auth.id}}"}}`
   - `/ws/subscribe` → allow `{"result": {}}` · deny `{"error": {"code": 403, "message": "forbidden"}}`
     (channel in `request.body.channel`)
   - `/ws/rpc` → `{"result": {"data": {…}}}` (method in `request.body.method`, payload in `request.body.data`)
3. Push from any workflow with an *HTTP request* step: URL = `terraform output realtime_publish_url`, headers
   `{"content-type":"application/json","X-API-Key":"<key>"}`, body `{"channel":"orders:{{shipment.orderId}}","data":{…}}`.
   Key: the GitHub secret `CENTRIFUGO_API_KEY_<ENV>` (also in Key Vault as `centrifugo-api-key`).
4. Client (`centrifuge` npm, v6): `new Centrifuge(realtime_url, { headers: { Authorization: 'Bearer ' + appJwt } })`.
   Browsers can't set WebSocket headers, so the SDK sends them in the connect frame (forwarded as `emulated_headers`);
   don't use `token`/`getToken` — that's Centrifugo's own JWT and skips the connect workflow.

Notes: publishing uses the public URL (`HTTP_ALLOW_PRIVATE_NETWORKS=false` blocks internal addresses). All hook calls
come from Centrifugo, so per-IP rate limits on `/ws/*` see one IP — rely on per-user (JWT) limits. 401/403 from a hook
become terminal disconnects (no reconnect loop). Custom domain: add it on the Container App (managed certificate)
rather than Front Door.

## Down and up again

**Down:** Actions → **Environment** → Run: environment, `down`, confirm = the environment name
(`prod` waits for its reviewers). Everything Terraform created is deleted and stops costing money
(the Key Vault is purged so the next up can reuse its name).

What survives: **MongoDB** (outside Terraform: workflows, records, users, workspaces) and the **GitHub
secrets**. What's lost: work queued in Redis (pending async steps, delayed/waiting runs) and the
static outbound IP if `static_outbound_ip` is on (update the Atlas access list after the next up).

**Up:** Actions → **Environment** → Run: environment, `up`. Same names, same URL, same secrets.

From a terminal instead: `gh workflow run Environment -f environment=staging -f action=down -f confirm=staging`
(or `-f action=up`).

Bootstrap resources are outside Terraform; remove them only when every environment is gone:

```bash
az group delete -n rg-shipflow-tfstate --yes
az ad app delete --id "$(az ad app list --display-name shipflow-github-actions --query '[0].appId' -o tsv)"
```

## Next hardening steps

- With `use_front_door = true`, the api/runtime apps also have public ingress; requests that skip Front Door
  can spoof `X-Forwarded-For` (per-IP rate limits). Add a WAF policy and/or check `X-Azure-FDID` in the app.
  (Default mode: only the web app is public.)
- Scale workers on queue backlog (`GET /api/health/load` via a KEDA `metrics-api` rule) instead of CPU.
- Atlas private endpoint instead of the NAT IP allow-list (needs M10+ and an Azure Private Link).
- Alerts: Container App restarts, 5xx at Front Door, Redis memory, Atlas connections.
