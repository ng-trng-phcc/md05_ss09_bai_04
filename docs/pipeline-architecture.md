# Pipeline architecture and source provenance

## Verified snapshot, not verified upstream CI success

- Application: QuickBite `user-service`, Java 17, Spring Boot 4.1.0, Gradle Wrapper 9.5.1.
- Original repository: https://github.com/ng-trng-phcc/md05_ss05_bai_04
- Original source commit: `5734a76ee28cc9a4fd164294fc3ac2b0080b2b9a` (GitHub commit API verified).
- Sanitized SS09-01 ancestor: `a4e2fe0d1aab76bc3faa1ee410da0daa7252ed97`.
- Inherited SS09-03 snapshot: `4877ca64af46e315da24d11a7a57d007eac021c0`, matches local HEAD, GitHub main and GitLab main at audit. Local working tree was clean. Snapshot extracted with `git archive` of that exact commit, not copied from a live working tree. No upstream modification.
- SS09-03 final pipeline: https://gitlab.com/ng-trng-phcc/md05_ss09_bai_03/-/pipelines/3247500288 — failed before runner execution, Jobs API `[]`. Therefore successful remote pipeline inheritance is **not** established.
- Runtime-only Dockerfile provenance: SS09-02 commit `4359c0d203dd126ee26ce036bb7f9d1fe88b79a6`, https://github.com/ng-trng-phcc/md05_ss09_bai_02 . Reuses Java 17 JRE, `/app`, exact `COPY build/libs/user-service.jar app.jar`, exec `java -jar`; adds pinned base, OCI labels and non-root UID. Corrects exposed port to **8081**, matching the inherited `${SERVER_PORT:8081}` configuration, rather than blindly copying the old 8080 example. No prior runtime-image success is inferred.
- Source substitution disclosure inherited from SS09-03: QuickBite replaces an unavailable compatible HRM source. No instructor approval is claimed. No additional application substitution in Exercise 04.

## Execution and transfer

```text
GitLab private project / protected main / push pipeline
  test_job [Gradle/JDK 17] <--> postgres:14-alpine (alias postgres)
    ./gradlew test -> JDBC readiness + 5 real repository tests + context test
    verify-test-results.sh -> JUnit XML + HTML reports (1 day)
          | stage success required; no filesystem shared with next job
  build_job [Gradle/JDK 17; no PostgreSQL; dependencies: []]
    ./gradlew build -x test
    executable user-service.jar + jar.sha256 + archive/config audit
    GitLab artifacts: build/libs/*.jar, build/libs/SHA256SUMS, jar.sha256 (1 day)
          | GitLab Runner downloads build_job artifacts in this same pipeline
  dockerize_job [Docker CLI 29.1.3] <-- TLS:2376 --> [DinD 29.1.3 service]
    sha256sum -c jar.sha256 -> docker build (runtime-only Dockerfile)
    docker create/cp/rm -> packaged JAR SHA equals downloaded/build SHA
    metadata/history checks + java -version (not application startup)
    Docker Hub PAT login -> docker push -> independent manifest + anonymous pulls
          |
  Docker Hub public distribution (owner not identified/configured yet)

GitHub public repository = coursework submission, not execution or image registry
```

Exactly three declared stages: `test`, `build`, `dockerize`. Normal stage ordering is not bypassed with `needs`. `dependencies: [build_job]` is artifact selection, not ordering. Dockerize never executes Gradle or downloads an old Exercise 03 JAR. A restrictive `.dockerignore` allows only Dockerfile and this one executable JAR, unlike `.gitignore`, which intentionally prevents JAR tracking. Scripts/docs/source/credentials are excluded from context.

## Preserved test semantics

PostgreSQL service is scoped only to `test_job`. Retained `quickbite_ss09_bai03_test` / `ci_ss09_bai03` names are hard-asserted by the inherited tests; they are disposable names in a **new isolated job**, not a connection to Exercise 03's databases. No shared/persistent database exists. Test-only password is a public disposable fixture; it is not a production or registry secret. `SPRING_DATASOURCE_*` uses `postgres:5432`, not localhost. JDBC readiness checks SQL authentication, database/user identity and major 14 with bounded retries before Hibernate. Profile `ci-test` disables seeding, uses `create-drop` and rejects embedded substitution. Random test JWT key is generated in test_job, not persisted as a secret.

All five genuine repository tests plus context smoke test and `VerifyTestResults.java` are inherited unchanged. The validator rejects missing/failing/skipped cases and requires actual PostgreSQL identity evidence. Source preservation is not a claim that these tests ran in Exercise 04.

## Security and job isolation

No global Java before_script or global service. `.gradle_job` applies only to test/build. Docker job has separate initialization. No DinD/test cross-inheritance, no Gradle in dockerize, no host socket, no local daemon changes, no VM/runner provisioned. Protected main + push-only publish rules deny merge requests, unprotected branches, web/API/manual/tag pipelines. Docker Hub variables must be protected, secret hidden/masked, expansion off. Since variables are project-level, malicious trusted-main scripts could still exfiltrate them: protect/review scripts and never enable debug traces.

Inherited hardening remains unchanged: DB username/password and JWT key have no secret fallbacks; demo seeder requires `QUICKBITE_BOOTSTRAP_PASSWORD`; seed disabled for tests. Runtime needs PostgreSQL, strong JWT configuration and bootstrap password when seeding is enabled. No production connection/application-readiness assertion is made. Public-source audit is a scoped sensitive-data review, not a production security certification or CVE audit.
