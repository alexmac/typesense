# Crashfix Image Build

This is the release-mode recipe for building and publishing the ARM64 Typesense crashfix image.

## Build configuration

- Builder: Ubuntu 20.04
- Compiler: GCC/G++ 10
- Build system: Bazel 6.2.0 through `ci_build_v2.sh`
- Typesense flags: `-O2`, `-g`, and `NDEBUG`
- Platform: `linux/arm64`
- Runtime image: Debian unstable

The binary includes debug symbols for stack traces, but it is an optimized release binary.

## Build and push

Run these commands from the worktree containing the exact source changes to publish:

```bash
set -e

IMAGE=xxx.dkr.ecr.us-west-2.amazonaws.com/prod/typesense:base-main-release-compile

# Confirm that only the intended source changes are present.
git status --short
git diff --check

# Start Docker Desktop separately if the engine is not already running.
docker info

# Authenticate to the ECR account.
aws sso login --profile eng
AWS_PROFILE=eng aws ecr get-login-password --region us-west-2 \
  | docker login --username AWS --password-stdin \
      xxx.dkr.ecr.us-west-2.amazonaws.com

# Build locally using the maintainer release path in Dockerfile.
docker buildx build \
  --platform linux/arm64 \
  --file Dockerfile \
  --tag "$IMAGE" \
  --load \
  --progress=plain \
  .

# Check the platform and embedded Typesense version before publishing.
docker image inspect "$IMAGE" \
  --format 'image_id={{.Id}} architecture={{.Architecture}} os={{.Os}}'
docker run --rm "$IMAGE" --version 2>&1 | head -1

# Publish the validated image.
docker push "$IMAGE"

# Confirm the remote manifest is ARM64 and record its immutable digest.
docker buildx imagetools inspect "$IMAGE"
AWS_PROFILE=eng aws ecr describe-images \
  --region us-west-2 \
  --repository-name prod/typesense \
  --image-ids imageTag=base-main-release-compile \
  --query 'imageDetails[0].{digest:imageDigest,pushedAt:imagePushedAt,size:imageSizeInBytes}' \
  --output json
```
