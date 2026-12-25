#!/bin/sh
# Run only inside the isolated GitLab DinD job. Does not start the application.
set -eu
image_ref=${1:?Usage: verify-image.sh IMAGE_REF}
test -s jar.sha256
test "$(wc -l < jar.sha256 | tr -d ' ')" = 1
test "$(awk 'NR==1 {print $2}' jar.sha256)" = build/libs/user-service.jar
sha256sum -c jar.sha256
mkdir -p verification
container_id=''
temp_dir=$(mktemp -d /tmp/ss09-bai04-jar.XXXXXX)
cleanup() {
  result=$?
  trap - EXIT
  if [ -n "$container_id" ]; then
    if ! docker rm -f "$container_id" > /dev/null; then result=1; fi
  fi
  rm -f "$temp_dir/app.jar" "$temp_dir/metadata.json" "$temp_dir/history.txt"
  rmdir "$temp_dir"
  exit "$result"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

test "$(docker image inspect "$image_ref" --format '{{.Config.WorkingDir}}')" = /app
test "$(docker image inspect "$image_ref" --format '{{json .Config.Entrypoint}}')" = '["java","-jar","app.jar"]'
test "$(docker image inspect "$image_ref" --format '{{.Config.User}}')" = 10001:10001
test "$(docker image inspect "$image_ref" --format '{{json .Config.ExposedPorts}}')" = '{"8081/tcp":{}}'
test "$(docker image inspect "$image_ref" --format '{{index .Config.Labels "org.opencontainers.image.revision"}}')" = "$CI_COMMIT_SHA"

docker image inspect "$image_ref" > "$temp_dir/metadata.json"
docker history --no-trunc "$image_ref" > "$temp_dir/history.txt"
for file in "$temp_dir/metadata.json" "$temp_dir/history.txt"; do
  if grep -Eq 'DOCKER_PASSWORD|DOCKER_USERNAME|dckr_pat_|glpat-|ghp_|BEGIN .*PRIVATE KEY' "$file"; then
    echo 'Unsafe credential marker in image metadata/history'; exit 1
  fi
  # Never print matched secret data, even on failure.
  if [ -n "${DOCKER_PASSWORD:-}" ] && grep -Fq -- "$DOCKER_PASSWORD" "$file"; then
    echo 'Registry credential detected in image metadata/history'; exit 1
  fi
done
mv "$temp_dir/metadata.json" verification/image-inspect.json
mv "$temp_dir/history.txt" verification/image-history.txt

container_id=$(docker create "$image_ref")
docker cp "$container_id:/app/app.jar" "$temp_dir/app.jar"
docker rm "$container_id" > /dev/null
container_id=''
expected_sha=$(awk 'NR==1 {print $1}' jar.sha256)
packaged_sha=$(sha256sum "$temp_dir/app.jar" | awk '{print $1}')
test "$expected_sha" = "$packaged_sha"
{
  printf 'Build artifact SHA-256: %s\n' "$expected_sha"
  printf 'Downloaded artifact SHA-256: %s\n' "$(sha256sum build/libs/user-service.jar | awk '{print $1}')"
  printf 'Image-packaged JAR SHA-256: %s\n' "$packaged_sha"
  printf 'JAR bytes: %s\n' "$(wc -c < build/libs/user-service.jar | tr -d ' ')"
  docker image inspect "$image_ref" --format 'Image ID: {{.Id}}; architecture: {{.Architecture}}; image bytes: {{.Size}}'
} > verification/integrity.txt
cat verification/integrity.txt
docker run --rm --entrypoint java "$image_ref" -version
