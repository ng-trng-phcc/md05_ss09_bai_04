# Module 05 · Session 09 · Bài 04 — GitLab CI → Docker Hub

**Trạng thái: BLOCKED về thực thi remote; không tuyên bố Docker push thành công.** Snapshot bài 03 đã commit và kiểm tra; pipeline bài 03 bị GitLab chặn trước khi tạo job vì yêu cầu xác minh tài khoản. Bài 04 có cấu hình ba stage, nhưng chưa có build artifact/image thật từ GitLab. Docker ID/PAT/Variables chưa được chủ tài khoản cung cấp qua giao diện bảo mật.

## 1. Mục tiêu và nguồn

Giữ PostgreSQL integration tests thật của bài 03, build executable JAR, chuyển **chính JAR của cùng pipeline** sang job DinD, đóng gói và phát hành Docker Hub. **GitLab** chạy CI; **Docker Hub** phân phối image; **GitHub** lưu bài nộp, không thay thế hai hệ thống kia.

- QuickBite `user-service`, Java 17, Spring Boot 4.1.0, Gradle Wrapper 9.5.1.
- Nguồn: https://github.com/ng-trng-phcc/md05_ss05_bai_04, commit `5734a76ee28cc9a4fd164294fc3ac2b0080b2b9a`.
- Kế thừa snapshot bài 03: `4877ca64af46e315da24d11a7a57d007eac021c0`; clean tree, khớp GitHub/GitLab khi audit. `git archive` lấy commit, không copy cây đang sửa/build outputs/.git/evidence cũ.
- Bài 03 chưa có remote CI thành công: [pipeline 3247500288](https://gitlab.com/ng-trng-phcc/md05_ss09_bai_03/-/pipelines/3247500288), failed với zero jobs. Không coi local preflight của bài 03 là kết quả GitLab bài 04.
- Dockerfile bài 02: commit `4359c0d203dd126ee26ce036bb7f9d1fe88b79a6`; tái sử dụng JRE-only + exact COPY + exec entrypoint. Đổi `EXPOSE` thành **8081** theo cấu hình thật, thêm digest pinning/labels/non-root. Không biên dịch trong Docker.
- Disclosure: kế thừa substitution QuickBite thay nguồn HRM tương thích chưa tìm được; không tuyên bố giảng viên phê duyệt. Không thay đổi ứng dụng thêm trong bài 04.

## 2. Kiến trúc

```text
test_job: ./gradlew test + PostgreSQL 14 + kiểm tra JUnit
    ↓ thành công
build_job: ./gradlew build -x test → user-service.jar + jar.sha256
    ↓ GitLab artifacts (expire_in: 1 day)
dockerize_job: dependencies [build_job] → xác minh SHA → Docker build runtime
    → trích JAR từ image, so SHA → PAT login → Docker Hub push
    → inspect manifest độc lập → anonymous pull theo tag và digest
```

Không được rebuild trong dockerize: mục tiêu chính là chứng minh truyền output giữa các job filesystem độc lập. Rebuild có thể tạo JAR khác và né tránh artifact-transfer learning objective. `stages` điều khiển thứ tự; `dependencies` chọn artifacts từ job trước, không vượt stage gate. `.gitignore` loại JAR khỏi Git; `.dockerignore` lại phải **cho phép đúng JAR** mà Runner tải xuống. Không cache thay artifacts.

## 3. Cấu hình CI đầy đủ

<!-- BEGIN CI -->
```yaml
default:
  image: gradle:9.5.1-jdk17@sha256:1d769ab80e82b12346e106ad8536a8f659d02167089bebef44448311ee6fb16f
  tags:
    - saas-linux-small-amd64

.gradle_job:
  before_script:
    - java -version
    - chmod +x ./gradlew
    - export GRADLE_USER_HOME="$CI_PROJECT_DIR/.gradle"

stages:
  - test
  - build
  - dockerize

test_job:
  extends: .gradle_job
  stage: test
  timeout: 15 minutes
  services:
    - name: postgres:14-alpine
      alias: postgres
  variables:
    # Disposable fixtures only. No host port is published; never reuse elsewhere.
    POSTGRES_DB: "quickbite_ss09_bai03_test"
    POSTGRES_USER: "ci_ss09_bai03"
    POSTGRES_PASSWORD: "ss09-bai03-disposable-only"
    SPRING_DATASOURCE_URL: "jdbc:postgresql://postgres:5432/quickbite_ss09_bai03_test"
    SPRING_DATASOURCE_USERNAME: "ci_ss09_bai03"
    SPRING_DATASOURCE_PASSWORD: "$POSTGRES_PASSWORD"
    SPRING_PROFILES_ACTIVE: "ci-test"
  script:
    - export JWT_SECRET_KEY="$(head -c 48 /dev/urandom | base64 | tr -d '\n')"
    - ./gradlew test
    - bash scripts/verify-test-results.sh
  artifacts:
    when: always
    reports:
      junit:
        - build/test-results/test/*.xml
    paths:
      - build/reports/tests/test/
      - build/test-results/test/*.xml
    expire_in: 1 day

build_job:
  extends: .gradle_job
  stage: build
  timeout: 15 minutes
  dependencies: []
  script:
    - ./gradlew build -x test
    - ls -lh build/libs/
    - sha256sum build/libs/*.jar | tee build/libs/SHA256SUMS
    - test -s build/libs/user-service.jar
    - sha256sum build/libs/user-service.jar > jar.sha256
    - bash scripts/verify-artifact.sh build/libs/user-service.jar "$(sha256sum build/libs/user-service.jar | cut -d ' ' -f 1)"
    - java scripts/VerifyPackagedJar.java build/libs/user-service.jar
  artifacts:
    paths:
      - build/libs/*.jar
      - build/libs/SHA256SUMS
      - jar.sha256
    expire_in: 1 day
    when: on_success

dockerize_job:
  stage: dockerize
  timeout: 20 minutes
  image: docker:29.1.3-cli@sha256:4fa0ee1f3a7e4354c4ea34558b6d4ee32859baf4973d4c8ccc8e7fe3dd730c04
  services:
    - name: docker:29.1.3-dind@sha256:173f284a4299164772a90f52b373e73e087583c0963f1334c9995f190ef6f3f5
      alias: docker
      variables:
        HEALTHCHECK_TCP_PORT: "2376"
  dependencies:
    - build_job
  variables:
    # /builds is shared by job/services; outside checkout so cleanup cannot erase it.
    # Requires an isolated hosted runner. Never publish this directory as artifacts.
    DOCKER_TLS_CERTDIR: "/builds/.ss09-bai04-dind-certs"
    DOCKER_CERT_PATH: "/builds/.ss09-bai04-dind-certs/client"
    DOCKER_TLS_VERIFY: "1"
    DOCKER_HOST: "tcp://docker:2376"
    DOCKER_CONFIG: "/tmp/ss09-bai04-docker-config"
    DOCKER_REPOSITORY: "md05-ss09-bai04-user-service"
    IMAGE_VERSION: "1.0.0"
    # Final submission targets 1.0.0; script refuses to overwrite any existing tag.
    PUBLISH_STABLE: "true"
  rules:
    - if: '$CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH && $CI_COMMIT_REF_PROTECTED == "true" && $CI_PIPELINE_SOURCE == "push"'
      when: on_success
    - when: never
  before_script:
    - |
      set -eu
      if [ "${CI_DEBUG_TRACE:-false}" = "true" ]; then
        echo 'Refusing registry authentication with CI_DEBUG_TRACE enabled'
        exit 1
      fi
      attempt=0
      until test -s "$DOCKER_CERT_PATH/ca.pem" &&
            test -s "$DOCKER_CERT_PATH/cert.pem" &&
            test -s "$DOCKER_CERT_PATH/key.pem" && docker info > /dev/null 2>&1; do
        attempt=$((attempt + 1))
        if [ "$attempt" -ge 30 ]; then
          echo 'TLS DinD readiness timeout; verify hosted runner certificate sharing'
          exit 1
        fi
        sleep 2
      done
    - docker version
    - docker info
    - apk add --no-cache curl jq
    - |
      set +x
      set -eu
      test -n "${DOCKER_USERNAME:-}"
      test -n "${DOCKER_PASSWORD:-}"
      umask 077
      mkdir -p "$DOCKER_CONFIG"
      printf '%s' "$DOCKER_PASSWORD" | docker login \
        --username "$DOCKER_USERNAME" --password-stdin
  script:
    - test -s build/libs/user-service.jar
    - sha256sum -c jar.sha256
    - sh scripts/publish-image.sh
  after_script:
    - |
      cleanup_status=0
      if docker logout; then :; else cleanup_status=1; fi
      rm -f "$DOCKER_CONFIG/config.json"
      exit "$cleanup_status"
  artifacts:
    when: on_success
    paths:
      - verification/
    expire_in: 1 day
```
<!-- END CI -->

`test_job`: PostgreSQL chỉ tồn tại trong job này, alias `postgres`, profile `ci-test`; JDBC readiness có giới hạn, xác minh database/user/major 14. Tên fixture bài 03 được giữ vì tests hard-assert chúng; môi trường job mới vẫn độc lập. Năm repository tests thật kiểm tra persist/read, query, unique constraint, wallet relationship/update, PostgreSQL identity; thêm một context test. Validator không chấp nhận thiếu/skip/fail. Lệnh giữ nguyên `./gradlew test` và JUnit/HTML reports một ngày. **Số test thực tế bài 04: chưa đo**, không ghi 6 pass khi chưa chạy.

`build_job`: chỉ chạy sau test thành công, giữ `./gradlew build -x test`, executable path `build/libs/user-service.jar` theo `bootJar.archiveFileName`; tạo `jar.sha256` từ output thật và audit archive/config. Artifact paths gồm `build/libs/*.jar`, checksum manifest; một ngày, on_success. Chưa có JAR/hash/size remote để báo cáo.

`dockerize_job`: image Docker CLI riêng, không inherit Java before_script. DinD service chỉ thuộc job này. Chỉ push pipeline trên protected default branch mới được publish; MR/fork/tag/web/API pipelines không chạy job publish. Preliminary dùng full source-SHA tag; final cấu hình `PUBLISH_STABLE=true` dùng `1.0.0`, từ chối nếu tag đã tồn tại để tránh overwrite.

## 4. DinD, networking và TLS

CLI gửi `docker info/login/build/push/inspect`; daemon thật nằm trong service `docker:29.1.3-dind`, alias `docker`. CLI một mình không cung cấp daemon. Hai image chính thức, version khớp và pin digest. Không mount socket máy thật, không mở host port, không sửa daemon/runner/VM.

TLS: `tcp://docker:2376`, verify enabled; certificates sinh tại `/builds/.ss09-bai04-dind-certs`, client đọc `client/`. GitLab tài liệu hóa `/builds` shared giữa job/services; đường dẫn nằm ngoài checkout để không bị xóa lúc checkout. Không giả định có mount `/certs/client` chỉ vì đặt biến. Kiểm tra đủ ba file và `docker info` với retry tối đa 30 lần; fail closed, không plaintext fallback. Actual TLS/runner executor chưa chứng minh khi không job nào chạy.

Hosted tag `saas-linux-small-amd64` có DinD privileged support theo docs; privileged là rủi ro breakout và cần isolated ephemeral runner. YAML không tự cấp quyền cho runner không hỗ trợ. Không dùng local DinD thay thế. [Chi tiết](docs/dind-configuration.md).

## 5. Docker Hub PAT và CI/CD Variables

**Docker ID chưa xác định; không suy đoán bằng tên GitHub/GitLab.** Chủ tài khoản đăng nhập/đăng ký Docker Hub, tạo public personal repository `md05-ss09-bai04-user-service`, xác nhận tag 1.0.0 còn trống, tạo PAT ngắn hạn Read & Write, không Delete. Nếu UI không hỗ trợ repo-specific scope, ghi rõ giới hạn thực tế.

Nhập trực tiếp ở [GitLab Settings → CI/CD → Variables](https://gitlab.com/ng-trng-phcc/md05_ss09_bai_04/-/settings/ci_cd), **không gửi token qua chat**:

| Key | Nội dung | Bảo vệ |
|---|---|---|
| `DOCKER_USERNAME` | Docker ID thật | Protected, scope All; masked nếu định dạng hỗ trợ |
| `DOCKER_PASSWORD` | Docker Hub PAT, không phải mật khẩu tài khoản | Protected; Masked and Hidden nếu hỗ trợ; expansion off |

Masked giảm lộ vô tình qua log; hidden giảm xem lại trên UI; protected giới hạn protected refs. Không chống CI script độc hại có quyền truy cập biến. Main phải protected; không bật CI_DEBUG_TRACE. Docker Hub PAT khác GitHub/GHCR/GitLab token. GitLab Container Registry không phải Docker Hub.

```sh
set +x
printf '%s' "$DOCKER_PASSWORD" | docker login \
  --username "$DOCKER_USERNAME" --password-stdin
```

Credentials ngoài Docker context/artifacts; temporary config + logout/cleanup trong job. Không dùng `-p`, build args, ENV hoặc labels chứa secret. PAT hết hạn/revoke thì phải thay `DOCKER_PASSWORD`; không tự revoke sau bài. [Quy trình đầy đủ](docs/registry-authentication.md).

## 6. Dockerfile runtime đầy đủ

<!-- BEGIN DOCKERFILE -->
```dockerfile
FROM eclipse-temurin:17-jre-alpine@sha256:2b4113ae80e31f103b284dd3bc3e008add670cf8555417b5b289fa1128f2f0a3

LABEL org.opencontainers.image.title="QuickBite user-service - SS09 Exercise 04" \
      org.opencontainers.image.source="https://github.com/ng-trng-phcc/md05_ss09_bai_04" \
      org.opencontainers.image.description="Java 17 runtime consuming the same-pipeline GitLab build artifact"

WORKDIR /app

COPY --chown=10001:10001 build/libs/user-service.jar app.jar

USER 10001:10001
EXPOSE 8081

ENTRYPOINT ["java", "-jar", "app.jar"]
```
<!-- END DOCKERFILE -->

Port mặc định thật là 8081 (`SERVER_PORT` có thể override), không phải ví dụ 8080. User không root. Runtime cần PostgreSQL và JWT secret; bootstrap password bắt buộc khi seed bật. Không khôi phục default secrets để làm app startup giả thành công.

Lệnh đã triển khai trong script, **chưa được job GitLab thực thi**:

```sh
sha256sum -c jar.sha256
IMAGE_REF="${DOCKER_USERNAME}/${DOCKER_REPOSITORY}:${IMAGE_VERSION}"
docker build --label "org.opencontainers.image.revision=${CI_COMMIT_SHA}" -t "$IMAGE_REF" .
sh scripts/verify-image.sh "$IMAGE_REF"
docker push "$IMAGE_REF"
```

Script thực tế bổ sung version/created labels và preliminary SHA tag. `verify-image.sh` dùng container dừng + `docker cp /app/app.jar`, so SHA build/download/package **trước push**, trap cleanup. Java version/entrypoint/workdir/port/revision/metadata/history cũng được kiểm tra. Thành công push không đồng nghĩa app healthy; không deploy DB thật hay tuyên bố readiness.

## 7. Kết quả và evidence

| Hạng mục | Kết quả xác thực |
|---|---|
| Private GitLab project | https://gitlab.com/ng-trng-phcc/md05_ss09_bai_04 |
| GitLab schema lint | Valid, không lỗi/cảnh báo; effective config đúng ba job/stage, không Java trong dockerize |
| Successful pipeline URL / job IDs | Chưa có; xem execution record |
| Actual implementation pipeline | [3247530029](https://gitlab.com/ng-trng-phcc/md05_ss09_bai_04/-/pipelines/3247530029), failed trước runner, zero jobs; simulation trả identity verification required |
| PostgreSQL / build / artifact download / DinD / login / push | Chưa chạy trong bài 04 |
| Artifact SHA / packaged SHA / image ID / image size | Chưa có, không dùng lại output bài 03 |
| Docker Hub URL / image reference / digest | Chưa xác minh namespace/repository; chưa publish |
| Remote manifest / public pull | Chưa thực hiện |

Screenshots chỉ được thêm khi có nội dung thật. Không có ảnh Variables/push/test thành công khi chưa có biến/job. Danh sách evidence và SHA-256 ở [evidence record](homework/session_09/exercise_04/evidence-status.md); các ảnh cấu hình nếu có chỉ chứng minh file, không chứng minh runtime.

<!-- BEGIN EVIDENCE -->
![Cấu hình ba stage thật — không phải bằng chứng job thành công](homework/session_09/exercise_04/03_gitlab_ci_three_stages.png)
![Dockerfile runtime thật](homework/session_09/exercise_04/04_artifact_based_dockerfile.png)
<!-- END EVIDENCE -->

## 8. Tái lập sau khi gỡ blocker

1. Chủ tài khoản hoàn thành **GitLab identity verification** qua UI chính thức, không bypass/trả phí/tạo privileged local runner.
2. Xác minh Docker ID, public repo rỗng, PAT và hai protected Variables như trên. Không gửi secret qua chat; không chụp màn hình token.
3. Kiểm tra main protected/can_push, lint static + simulation; xem runner TLS/shared-volume thực tế. Không tắt TLS nếu chưa điều tra.
4. Nếu cần preliminary run, review commit đặt `PUBLISH_STABLE=false` để dùng full source-SHA tag. Audit actual test results, build artifacts, artifact download, TLS, login, build, hash và push; thu evidence thật. Không override qua pipeline variables.
5. Cấu hình cuối đã đặt `PUBLISH_STABLE=true`, `IMAGE_VERSION=1.0.0`. Final commit message `25-12-26 | md05_ss09_bài_04`, push cùng SHA GitLab/GitHub. Kiểm tra pipeline đủ ba stage, timestamps, OCI revision = final SHA và public digest/pull. Nếu 1.0.0 đã tồn tại, script dừng, không tự overwrite.
6. Cập nhật Release notes bằng final pipeline/digest; không tạo vòng lặp commit evidence bất tận. Báo PARTIAL/BLOCKED nếu còn thiếu thực thi.

## 9. Tài liệu chi tiết

- [Nguồn, kiến trúc, isolation](docs/pipeline-architecture.md)
- [Official research](docs/research-notes.md)
- [DinD và TLS](docs/dind-configuration.md)
- [Registry authentication](docs/registry-authentication.md)
- [Artifact/image execution record](docs/artifact-and-image-verification.md)
- [Lệnh đã thực thi, phân biệt workstation/CI](homework/session_09/exercise_04/linux_commands.txt)

Audit nguồn giữ nguyên required env cho database/JWT/bootstrap, không commit actual .env/JAR/cache/token/certificates. Đây không phải CVE scan hay chứng nhận production security. Hai bài trước và hạ tầng dùng chung không được sửa.
