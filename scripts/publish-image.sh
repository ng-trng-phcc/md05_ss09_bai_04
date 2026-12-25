#!/bin/sh
# No compilation here: build_job must have supplied the exact JAR and manifest.
set -eu
test "$CI_COMMIT_BRANCH" = "$CI_DEFAULT_BRANCH"
test "$CI_COMMIT_REF_PROTECTED" = true
test "$CI_PIPELINE_SOURCE" = push
case "$DOCKER_USERNAME" in *[!a-z0-9_-]*|'') echo 'Invalid Docker namespace'; exit 1;; esac
test "$DOCKER_REPOSITORY" = md05-ss09-bai04-user-service
tag=$CI_COMMIT_SHA
if [ "$PUBLISH_STABLE" = true ]; then tag=$IMAGE_VERSION; fi
image_ref="${DOCKER_USERNAME}/${DOCKER_REPOSITORY}:${tag}"
mkdir -p verification
temp_dir=$(mktemp -d /tmp/ss09-bai04-registry.XXXXXX)
cleanup() {
  result=$?
  trap - EXIT
  rm -f "$temp_dir/repository.json" "$temp_dir/tag.json" "$temp_dir/anonymous/config.json"
  if [ -d "$temp_dir/anonymous" ]; then rmdir "$temp_dir/anonymous"; fi
  rmdir "$temp_dir"
  exit "$result"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Refuse any existing destination tag; 401/403/429/network errors are not absence.
repository_url="https://hub.docker.com/v2/repositories/${DOCKER_USERNAME}/${DOCKER_REPOSITORY}"
status=$(curl --silent --show-error --location --output "$temp_dir/repository.json" --write-out '%{http_code}' "$repository_url/")
test "$status" = 200
jq -e --arg owner "$DOCKER_USERNAME" --arg name "$DOCKER_REPOSITORY" \
  '.namespace == $owner and .name == $name and .is_private == false' "$temp_dir/repository.json" > /dev/null
status=$(curl --silent --show-error --location --output "$temp_dir/tag.json" --write-out '%{http_code}' "$repository_url/tags/$tag/")
if [ "$status" != 404 ]; then
  printf 'Refusing publication: destination tag check returned HTTP %s (requires 404)\n' "$status"
  exit 1
fi

sha256sum -c jar.sha256
docker build \
  --label "org.opencontainers.image.revision=${CI_COMMIT_SHA}" \
  --label "org.opencontainers.image.version=${tag}" \
  --label "org.opencontainers.image.created=${CI_JOB_STARTED_AT}" \
  -t "$image_ref" .
sh scripts/verify-image.sh "$image_ref"

# Preserve docker push's actual exit status, not the status of a logging pipeline.
if docker push "$image_ref" > verification/push.log 2>&1; then
  cat verification/push.log
else
  cat verification/push.log
  exit 1
fi
digest=$(sed -n 's/.*digest: \(sha256:[a-f0-9]*\) size:.*/\1/p' verification/push.log | tail -n 1)
printf '%s\n' "$digest" | grep -Eq '^sha256:[a-f0-9]{64}$'

# Independent manifest lookup and anonymous pulls, without the publishing PAT.
mkdir -m 700 "$temp_dir/anonymous"
DOCKER_CONFIG="$temp_dir/anonymous" docker buildx imagetools inspect "$image_ref" > verification/remote-manifest.txt
cat verification/remote-manifest.txt
remote_digest=$(awk '$1 == "Digest:" {print $2; exit}' verification/remote-manifest.txt)
test "$digest" = "$remote_digest"
DOCKER_CONFIG="$temp_dir/anonymous" docker pull "$image_ref"
immutable_ref="${DOCKER_USERNAME}/${DOCKER_REPOSITORY}@${digest}"
DOCKER_CONFIG="$temp_dir/anonymous" docker pull "$immutable_ref"
test "$(docker image inspect "$immutable_ref" --format '{{index .Config.Labels "org.opencontainers.image.revision"}}')" = "$CI_COMMIT_SHA"
{
  printf 'Image reference: %s\n' "$image_ref"
  printf 'Registry manifest/index digest: %s\n' "$digest"
  printf 'Immutable reference: %s\n' "$immutable_ref"
  printf 'Source revision: %s\n' "$CI_COMMIT_SHA"
  printf 'Pipeline: %s\n' "$CI_PIPELINE_URL"
  printf 'Anonymous tag and digest pulls: PASS\n'
} > verification/publication.txt
cat verification/publication.txt
