#!/bin/sh
# A failed step must fail the solve. Previously a failed copy was ignored, the
# script still exited 0, ~/python.digest was never written, and the *validation*
# reported "`~/python.digest` was not found" for what was really a registry
# failure during solve.
set -e
echo "Solving module-04: Image Digests and Mirroring" >> /tmp/progress.log

runuser -l rhel << 'RHEL_EOF'
set -e
. ~/.bashrc || true

# registry.access.redhat.com rate-limits anonymous pulls. A full-size rehearsal
# hits it from dozens of workers at once, and a single 429 was enough to abort
# the copy. Retry with backoff instead of failing the module.
retry() {
  _n=1
  _delay=5
  while [ "$_n" -le 5 ]; do
    if "$@"; then
      return 0
    fi
    echo "  retry $_n/5 failed: $*" >> /tmp/progress.log
    if [ "$_n" -eq 5 ]; then
      return 1
    fi
    sleep "$_delay"
    _delay=$((_delay * 2))
    _n=$((_n + 1))
  done
}

# Fail clearly if the lab did not export the mirror registry.
: "${REGISTRY:?REGISTRY is not set — cannot mirror to the workshop registry}"

# --preserve-digests copies the manifest verbatim so the mirror keeps Red Hat's exact
# index digest (without it skopeo re-serializes the index and the digest changes).
# --authfile keeps skopeo off its unreadable default path under runuser -l (no
# XDG_RUNTIME_DIR). Registry is anonymous, so a missing authfile is harmless.
retry skopeo copy --all --preserve-digests --remove-signatures --authfile /home/rhel/.config/containers/auth.json --digestfile /home/rhel/python.digest docker://registry.access.redhat.com/hi/python:3.12 docker://${REGISTRY}/python:3.12
podman tag rhhi-demo:hardened ${REGISTRY}/rhhi-demo:hardened
retry podman push --digestfile /home/rhel/image.digest ${REGISTRY}/rhhi-demo:hardened
RHEL_EOF
echo "module-04 solve complete" >> /tmp/progress.log
