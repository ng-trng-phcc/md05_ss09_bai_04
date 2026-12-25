# Artifact and image verification — honest execution record

## Status: BLOCKED pending GitLab account verification and registry preparation

Implementation is not a successful Docker publication. No Exercise 04 test/build/dockerize runner job has been verified. Do not substitute Exercise 03 local outputs or a local Docker push for required GitLab execution.

## Dependency audit

Exercise 03 final local/GitHub/GitLab source commit: `4877ca64af46e315da24d11a7a57d007eac021c0`.
Latest pipeline: https://gitlab.com/ng-trng-phcc/md05_ss09_bai_03/-/pipelines/3247500288 , `failed`, no jobs. Previous reports describe six local passing tests on PostgreSQL 14.25, but those are **upstream local preflight**, not Exercise 04 or successful inherited GitLab CI. No generated JAR/build directory was copied. `build.gradle` names the executable `build/libs/user-service.jar`; this name is source-verified but not confirmed from a new remote build output.

## Required measurements

| Measurement | Actual Exercise 04 result |
|---|---|
| Test job ID / result | Not executed |
| PostgreSQL server version / connectivity | Not measured; configured `postgres:14-alpine` |
| Total / passed / failed / skipped tests | Not measured; source preserves 5 DB cases + 1 context case |
| Build job ID / result | Not executed |
| Executable JAR | Configured `build/libs/user-service.jar`; remote output not generated |
| JAR size / original SHA-256 | Unavailable |
| Artifact retention | `expire_in: 1 day`, `when: on_success` for build |
| Dockerize job ID / result | Not executed |
| Artifact download log | Unavailable; YAML uses `dependencies: [build_job]` |
| Downloaded / image-packaged JAR SHA-256 | Unavailable |
| Actual Docker CLI / daemon versions | Unavailable; both images selected at 29.1.3 |
| TLS connectivity / Docker login | Not executed |
| Docker build / local CI image ID / image size | Not executed / unavailable |
| Base image | `eclipse-temurin:17-jre-alpine`, pinned checked index in Dockerfile |
| Actual Docker Hub owner / repository URL | Not established; no constructed URL reported as verified |
| Published image / version / timestamp | Not published; target version 1.0.0 |
| Registry digest / manifest size | Unavailable |
| Independent manifest / anonymous pulls | Not executed |
| Application startup / health | Not tested; outside minimum packaging scope |

## Implemented checks to be proven at runtime

`build_job` runs `./gradlew build -x test`, existing archive validation and new mandatory-secret application-resource audit, then produces the checksum of its own executable JAR. `dockerize_job` verifies manifest and downloads, builds only from Dockerfile+JAR, creates a stopped container, copies `/app/app.jar`, checks all three hashes match before push, and removes temporary container/files on exit. Image metadata/history must not contain registry-secret markers or the actual publishing PAT; actual scan success remains unproven. Java version, working directory, non-root user, entrypoint, port and source revision are checked.

Publishing script records push output with actual exit status, compares remote manifest/index digest, performs credential-free tag and immutable-digest pulls in a separate `DOCKER_CONFIG`, and checks pulled image revision. Image configuration ID, index digest and platform digest are distinct identifiers. Anonymous layer reuse does not negate authentication independence. No persistent DB/deployment is started and no app health is claimed.

## Evidence policy

Only real available evidence will be committed. Runtime screenshots cannot exist before runtime jobs. Variables screenshot must show actual configured key flags without values. Missing evidence remains explicitly missing; no rendered mock pipeline/log/registry screenshots are permitted. `homework/session_09/exercise_04/` contains the executed command record and only applicable authentic screenshots. Evidence screenshots refer to the commit/run shown, not necessarily the final source commit. Final source commit and blocked/successful pipeline belong in release notes to avoid an evidence-commit loop.
