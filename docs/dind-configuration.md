# Docker-in-Docker configuration

## Selected, not yet executed

| Property | Configuration / observed status |
|---|---|
| Docker CLI image | `docker:29.1.3-cli` pinned to checked index in `.gitlab-ci.yml` |
| Docker daemon service | `docker:29.1.3-dind`, matching pinned version |
| Actual CLI / server version output | Unavailable: no executed Exercise 04 job yet |
| Runner selection | GitLab-hosted `saas-linux-small-amd64` |
| Available runner observed | ID `54907241`, `k8s.saas-linux-small-amd64.runners-manager.gitlab.com/default`, online, linux/amd64, runner `19.8.0~pre.26.g50d9c9e6` |
| Selected executor | Runtime-unverified: current hosted docs describe docker+machine; observed manager description includes k8s. Actual executor cannot be inferred from the name. |
| Documented small capacity | 2 vCPU, 8 GB RAM, 30 GB disk; not allocated while account is blocked |
| Namespace quota | Free plan; API reported monthly/total/purchased minutes used = 0; remaining entitlement not exposed |
| Docker endpoint | `tcp://docker:2376` on the isolated job network |
| TLS daemon certificate directory | `/builds/.ss09-bai04-dind-certs` |
| TLS client certificate directory | `/builds/.ss09-bai04-dind-certs/client` |
| Client verification | `DOCKER_TLS_VERIFY=1` |
| Registry config | `/tmp/ss09-bai04-docker-config`, outside checkout/context/artifacts |

`docker` is the explicit service alias; it resolves within the job/service network. The CLI is a client, not a daemon. The DinD service runs a separate Docker daemon and builds images inside its own ephemeral environment; it does not use `/var/run/docker.sock` from the physical workstation. No host TCP port is published.

## Certificate sharing and readiness

Official GitLab services documentation explicitly describes `/builds` as shared by job and services. Certificates are generated under a fixed assignment-specific subdirectory **outside** checkout, so source checkout cleanup cannot erase them. Isolation relies on the selected hosted job architecture; do not reuse this fixed path on a shared concurrent filesystem without a separate design review. Artifact paths contain only JARs/checksum or `verification/`, not `/builds`. Merely setting `/certs/client` variables would not create a runner mount.

The job waits at most 30 attempts with 2-second pauses. It requires nonempty ca.pem, cert.pem, key.pem and successful TLS `docker info`; timeout fails closed without reading/logging key files. Then actual `docker version`/`docker info` outputs establish daemon/client identity. They have not yet run here. No mixed port/TLS configuration, no plaintext fallback.

Conventional DinD requires runner-side privileged services. Hosted `saas-linux-*` supports DinD per official docs. This increases container breakout risk; trust boundaries are hosted ephemeral job isolation, private project/protected main, reviewed scripts, and short-lived PAT. YAML cannot enable privilege on an unsupported runner. No shared runner, VM, local daemon or security policy was changed.

## Actual troubleshooting

The verified upstream Exercise 03 pipeline has zero jobs and an identity-verification blocker. No DinD attempt exists, so there is no evidence of Docker network, TLS, privileged-service, login, image-build or registry failure. Do not label those hypothetical issues as observed failures. If runner architecture cannot share certificates safely when execution becomes possible, stop and report it rather than disable TLS or expose a local socket. Rootless BuildKit could be discussed separately but is not substituted for required DinD.

Exercise 04 independently confirms the restriction: pipeline `3247530029` at `562ffa9e1ed3ea9b056151f8a6e43a6bd49794ba` is failed with no jobs and no start time; its CI Lint simulation explicitly returns `Identity verification is required in order to run CI jobs`. No runner was allocated. Static CI Lint is valid with no warnings/errors, which does not prove runtime certificate sharing.

See [verification](artifact-and-image-verification.md) for Exercise 04's own lint/pipeline status.
