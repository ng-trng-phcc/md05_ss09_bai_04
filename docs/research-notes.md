# Official research notes — SS09 Exercise 04

Reviewed 2026-12-26 using official pages (no credentials collected).

## References and decisions

| Official reference | Finding applied here |
|---|---|
| https://docs.gitlab.com/ci/docker/docker_in_docker/ | Separate Docker CLI/job and DinD/daemon service; conventional DinD needs privileged runner support. Explicit matching versions; TLS preferred. YAML cannot grant unsupported runner privileges. |
| https://docs.gitlab.com/ci/docker/using_docker_build/ | Docker builds run inside GitLab; installing the CLI alone does not start a daemon. No host socket binding. |
| https://docs.gitlab.com/ci/docker/authenticate_registry/ | Registry authentication is distinct from daemon TLS. Authenticate in the job, never in a Dockerfile. |
| https://docs.gitlab.com/ci/variables/ | Use protected variables on protected refs; hidden/masked secret, expansion off. Masking reduces accidental leakage, not exfiltration by malicious CI scripts. Review all trusted-branch CI changes. |
| https://docs.gitlab.com/ci/jobs/job_artifacts/ | `build_job` uploads outputs; `dependencies: [build_job]` downloads that same pipeline's artifacts. Cache is not artifact transfer. One-day expiry is configured; keep-latest settings can retain artifacts longer. |
| https://docs.gitlab.com/ci/yaml/ | `stages` controls normal sequential scheduling; `dependencies` selects earlier artifact producers without bypassing ordering. Job-specific services/before_script prevent cross-image inheritance. |
| https://docs.gitlab.com/ci/docker/docker_build_troubleshooting/ | Diagnose alias, ports, daemon startup and missing certificates; do not solve runner restrictions by exposing the workstation socket or disabling protections. |
| https://docs.gitlab.com/ci/runners/hosted_runners/linux/ | `saas-linux-small-amd64` documented as 2 vCPU, 8 GB RAM, 30 GB storage; supported privileged DinD on isolated hosted jobs. Documentation describes docker+machine, but available runner metadata is newer and actual executor must be read from executed logs. |
| https://docs.gitlab.com/ci/services/#shared-builds-directory | `/builds` is shared by job and services. TLS directory is outside checkout to avoid checkout cleanup and excluded from artifact paths. Never assume variables alone mount `/certs/client`. |
| https://docs.docker.com/security/access-tokens/personal-access-tokens/ | User creates a short-lived Docker Hub PAT, Read & Write without Delete; do not use account password. Record actual restriction capabilities when configured. |
| https://docs.docker.com/reference/cli/docker/login/ | `--password-stdin` avoids command-line password exposure; dedicated temporary `DOCKER_CONFIG`, logout and cleanup. |
| https://docs.docker.com/reference/cli/docker/image/tag/ | Format is namespace/repository:tag. Docker ID must be established, not inferred from GitHub/GitLab. Tags are mutable unless registry enforces immutability; commit tags are only immutable by convention. |
| https://docs.docker.com/reference/cli/docker/image/push/ | Actual push must return a published manifest/index digest. This differs from config image ID, platform digest and total image size. |

## Registry availability checked anonymously

Registry V2 manifest requests returned HTTP 200 for:

| Image | Verified index digest |
|---|---|
| `gradle:9.5.1-jdk17` | `sha256:1d769ab80e82b12346e106ad8536a8f659d02167089bebef44448311ee6fb16f` |
| `docker:29.1.3-cli` | `sha256:4fa0ee1f3a7e4354c4ea34558b6d4ee32859baf4973d4c8ccc8e7fe3dd730c04` |
| `docker:29.1.3-dind` | `sha256:173f284a4299164772a90f52b373e73e087583c0963f1334c9995f190ef6f3f5` |
| `eclipse-temurin:17-jre-alpine` | `sha256:2b4113ae80e31f103b284dd3bc3e008add670cf8555417b5b289fa1128f2f0a3` |

All support Linux amd64. These are upstream base/tool-image checks, not proof of building or publishing the assignment image. Selected images are pinned to the checked indexes; dependency/CVE scanning is not claimed.

## TLS implementation

`DOCKER_HOST=tcp://docker:2376`, `DOCKER_TLS_VERIFY=1`; daemon generates certificates under `/builds/.ss09-bai04-dind-certs`, client uses its `client/` subdirectory. GitLab documents the shared `/builds` volume. The path is outside `$CI_PROJECT_DIR`, not copied into Docker context, and never uploaded. It contains a per-job CA/private key and must remain inside the isolated ephemeral job. This avoids assuming an unverified runner-specific `/certs/client` mount. Bounded readiness checks require all three client files and successful authenticated `docker info`. Actual sharing and TLS remain runtime-unverified until GitLab permits jobs. No plaintext fallback is configured.

## Observed restrictions (not hypothetical failures)

Exercise 03's final push pipeline `3247500288` at `4877ca64af46e315da24d11a7a57d007eac021c0` is `failed` with zero jobs. Its source reports GitLab identity verification required. Free namespace API reports zero total/monthly/purchased minutes used; it does not return the remaining entitlement. No purchase was made. Account identity restriction, not exhausted compute or DinD incompatibility, is the demonstrated upstream blocker. Exercise 04's own API results are recorded separately in the verification report.
