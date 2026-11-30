# Optional deployment to Google Cloud Run

Cloud deployment is disabled by default. Building, releasing and self-hosting
Probably require no Google Cloud account. Set the repository Actions variable
`ENABLE_CLOUD_DEPLOYMENT` to `true` only after configuring your own cloud project
and the prerequisites below. Leave it unset for an ordinary open-source fork.

The workflow builds a Linux server, publishes a GitHub release and deploys the
existing `probably-app` and `probably-worker` services in `us-west1`. Deployments
run from `main`; tag workflows build releases without obtaining deployment access.

## Prerequisites

The target project must have active billing, an accessible Artifact Registry
repository named `probably`, and the two existing Cloud Run services. Their
configured PostgreSQL instance must be running. The workflow does not recreate
services or overwrite database bindings, service accounts, IAM or runtime secrets.

Enable the Cloud Run, Artifact Registry, IAM, Service Account Credentials and
Security Token Service APIs as needed. A service account used by the workflow
needs permission to update the target services, write to the image repository and
act as their existing runtime service account. Scope these grants to the relevant
resources wherever possible.

## GitHub Actions authentication

Use Workload Identity Federation with GitHub's OIDC issuer
`https://token.actions.githubusercontent.com`. No service-account JSON key is
required or stored in GitHub.

Configure the provider with `google.subject=assertion.sub` and map the numeric
`repository_id` and `repository_owner_id` claims. Restrict its attribute condition
to the intended repository ID, owner ID, `refs/heads/main`, and this workflow's
`workflow_ref`. Numeric IDs prevent a deleted repository name from being reused
to obtain access. Grant `roles/iam.workloadIdentityUser` on the deployment service
account only to the matching repository principal set in that pool.

Set these repository **Actions variables**:

| Variable | Value |
| --- | --- |
| `GCP_PROJECT_ID` | Target project ID |
| `GCP_WORKLOAD_IDENTITY_PROVIDER` | `projects/PROJECT_NUMBER/locations/global/workloadIdentityPools/POOL/providers/PROVIDER` |
| `GCP_DEPLOY_SERVICE_ACCOUNT` | Deployment service-account email |

The deployment job already requests `id-token: write`. It obtains short-lived
credentials through `google-github-actions/auth`; do not add a `GCP_SA_KEY` secret.

## Runtime configuration

Keep database/provider credentials in the existing Cloud Run configuration or
Secret Manager. Image deployments use `gcloud run services update` with only the
image and `RUNTIME_MODE` changed, preserving the remaining configuration.

`DATABASE_URL` and a unique random `SESSION_SECRET` of at least 32 bytes are
required. Public fallback signing keys and unresolved secret-manager placeholders
are rejected at application startup. If a running service used a former default,
rotate the actual secret before deploying; changing source alone cannot secure
an existing installation. Use a Secret Manager reference for the session key and
grant its runtime service account access to that specific secret. Changing the
session key invalidates old cookies.

Changing a PostgreSQL environment variable does not rotate an existing database
role's password. Update the role and all clients together when rotation is needed.
Do not seed a development account in production.

## Release and validation

```bash
python3 .github/actions/semver/test.py
python3 .github/actions/release-notes/test.py
```

The release automation handles the first release with no earlier tag, skips
prerelease tags when choosing a semantic version, and recognizes scoped
conventional commits. Cursor-generated release notes are optional. Without its
API key, the workflow skips installation and renders commit subjects as data.

Push to `main` or dispatch `deploy.yml` on `main`. Watch the workflow through both
build and deployment, then verify the latest-ready revision and traffic on each
service. A successful build alone does not mean the application was deployed.

If Google returns `BILLING_DISABLED`, restore billing before retrying. A suspended
Cloud SQL instance must recover before the application's startup migrations can
succeed. Check the app's public health endpoint and the worker's authenticated
health endpoint after rollout.
