#!/usr/bin/env bash
set -Eeuo pipefail

: "${GITHUB_SHA:?Expected release commit}"
: "${IMAGE_REPOSITORY:?Expected ECR repository}"
: "${IMAGE_DIGEST:?Expected verified manifest digest}"
: "${API_BASE_URL:?Expected HTTPS application URL}"
[[ "$GITHUB_SHA" =~ ^[a-f0-9]{40}$ && "$IMAGE_DIGEST" =~ ^sha256:[a-f0-9]{64}$ ]]
[[ "$IMAGE_REPOSITORY" =~ ^[0-9]{12}\.dkr\.ecr\.[a-z0-9-]+\.amazonaws\.com/[a-z0-9._/-]+$ ]]
[[ "$API_BASE_URL" == https://* ]]

release=(task-api -n prod)
history() {
    timeout 30 helm history "${release[@]}" -o json
}
health() {
    API_BASE_URL="$API_BASE_URL" bash task-3/scripts/healthcheck.sh &&
        curl -fsS --connect-timeout 5 --max-time 10 "${API_BASE_URL%/}/api/version" |
        jq -e --arg expected "$1" '.version == $expected' >/dev/null
}

timeout 45 kubectl -n prod --request-timeout=10s get deployment task-api-task-api >/dev/null
timeout 75 kubectl -n prod wait --timeout=60s --for=condition=Ready externalsecret/task-api-task-api-db
previous_revision=$(history | jq -er 'last | select(.status == "deployed") | .revision')
deployment_image() {
    kubectl -n prod --request-timeout=10s get deployment task-api-task-api \
    -o 'jsonpath={.spec.template.spec.containers[?(@.name=="task-api")].image}'
}
previous_image=$(deployment_image)
[[ "$previous_image" =~ @sha256:[a-f0-9]{64}$ ]]
previous_version=$(curl -fsS --connect-timeout 5 --max-time 10 "${API_BASE_URL%/}/api/version" |
    jq -er '.version | select(test("^[a-f0-9]{40}$"))')
health "$previous_version"
printf 'Recovery target: Helm revision %s, image %s, version %s\n' "$previous_revision" "$previous_image" "$previous_version"

if timeout 650 helm upgrade task-api task-4/charts/task-api -n prod --reuse-values \
    --set-string "image.repository=$IMAGE_REPOSITORY,image.digest=$IMAGE_DIGEST" \
    --wait=watcher --timeout 5m --rollback-on-failure &&
    [[ "$(deployment_image)" == "$IMAGE_REPOSITORY@$IMAGE_DIGEST" ]] && health "$GITHUB_SHA"; then
    exit 0
fi

echo 'Release verification failed. Checking Helm recovery.' >&2
active_revision=$(history | jq -er 'last | .revision') || exit 1
if [[ "$active_revision" != "$previous_revision" ]]; then
    timeout 350 helm rollback "${release[@]}" "$previous_revision" --wait=watcher --timeout 5m
fi
[[ "$(deployment_image)" == "$previous_image" ]]
health "$previous_version"
echo 'Previous application version verified after recovery.' >&2
exit 1
