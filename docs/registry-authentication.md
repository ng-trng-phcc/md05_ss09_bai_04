# Docker Hub authentication and manual preparation

## Current status

Actual Docker ID: **not established**. No local Docker config exists; existing coursework contained no verified Docker Hub namespace. No account name, repository ownership, destination tag absence, PAT scope or CI login success is assumed. GitHub/GitLab username `ng-trng-phcc` is not evidence of a Docker ID. No token was requested in the conversation, read from a credential store, printed, committed or captured.

An isolated browser visited Docker Hub and displayed Sign in / Sign up. This is not evidence that no existing user account exists. Project Variables API returned an empty list. Main is actually protected with owner push access; no credential variables were fabricated. Pipeline-variable overrides are disabled for this project (`no_one_allowed`), independent of stored protected credential Variables.

## Account owner steps (official UI)

1. If needed, register at https://hub.docker.com/signup and complete verification yourself. Otherwise sign in and confirm your **Docker ID**, not display name. You may communicate the public ID; never send the PAT in chat.
2. Under the personal namespace create public repository `md05-ss09-bai04-user-service` after source/image-content audit. Description: QuickBite Java 17 user-service, GitLab CI artifact packaging, SS09 Exercise 04. No paid plan required. Check that `1.0.0` does not exist; stop if it holds unrelated content. An existing unrelated tag must never be overwritten/deleted.
3. At https://app.docker.com/settings/personal-access-tokens create `rikkei-ss09-bai04-gitlab-ci`, shortest suitable expiry, **Read & Write**, no Delete/admin permissions. Restrict to this repository if the account UI supports it. Personal PATs may be namespace-wide rather than repository-scoped: record the actual limitation, do not claim a restriction not offered. Token creation requires your direct interaction. Do not screenshot its generated value.
4. Open https://gitlab.com/ng-trng-phcc/md05_ss09_bai_04/-/settings/ci_cd and expand Variables. Enter values directly there; exactly these credential keys:

| Key | Value entered by owner | Settings |
|---|---|---|
| `DOCKER_USERNAME` | Verified Docker ID | Variable; scope All; Protected; Masked if supported by its length/format, otherwise Visible |
| `DOCKER_PASSWORD` | Docker Hub PAT (not password) | Variable; scope All; Protected; Masked and Hidden where supported; expansion disabled |

5. Confirm main is protected and the owner can push. Never weaken protection to make variables appear. Do not expose protected variables to merge-request/fork pipelines. Capture only the **closed Variables list**, with key names and flags, never a value field.

## Login implemented

```sh
set +x
printf '%s' "$DOCKER_PASSWORD" | docker login \
  --username "$DOCKER_USERNAME" --password-stdin
```

Both values come exclusively from GitLab Variables. `DOCKER_PASSWORD` deliberately retains the assignment's name but stores a PAT. Docker Hub PAT is not GitHub GHCR PAT, GITHUB_TOKEN, GitLab PAT or CI_JOB_TOKEN. `CI_REGISTRY_*` authenticates GitLab Container Registry, not required Docker Hub. Docker login alone does not imply permission to use Docker Hub's management API.

Temporary Docker client config is outside Docker context and artifacts, `umask 077`, removed by job cleanup after logout. No credentials are supplied as Docker build args, Dockerfile ENV, OCI labels, command-line password args or artifact content. Authenticated registry APIs are not logged. Public Hub repository/tag checks refuse non-200/non-404 responses rather than treating network/auth/rate-limit errors as tag absence. Preflight cannot eliminate races; keep this assignment the sole writer.

`rules` permits publish only protected default-branch **push** pipelines. Initial runs use full source-SHA tags. Final `PUBLISH_STABLE=true` publishes version `1.0.0` only if absent. Tags are mutable; the script refuses an existing target tag and the immutable digest is the content reference. A rerun after a completed push intentionally needs reviewed tag/version handling, not automatic overwrite.

Masked/hidden variables reduce UI/log accidents, **not** malicious script access. Review CI changes, protect main, keep CI_DEBUG_TRACE off and never dump environment or Docker config. Protected project variables can exist in other protected-branch jobs; do not echo or map them into PostgreSQL service settings. This configuration authenticates only dockerize.

## Lifecycle

Preserve the assignment variables for reproducibility while PAT is valid. Do not revoke automatically. On expiry/revocation replace only `DOCKER_PASSWORD` through the secure UI before another publication. If publishing is no longer needed, revoke this exact Docker PAT in Docker settings and remove its GitLab secret variable. Never revoke unrelated credentials or alter existing authentication sessions.
