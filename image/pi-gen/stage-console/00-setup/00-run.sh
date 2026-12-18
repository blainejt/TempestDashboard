#!/bin/bash -e
# FB Changed (20261218): created this host-side stage step. It copies the
# helper files into the image and downloads the published Tempest Dashboard
# arm64 release file. A wrong checksum stops the build.

SETUP_DIR="${ROOTFS_DIR}/opt/sd-image-setup"
install -d -m 755 "${SETUP_DIR}"
cp -a files/. "${SETUP_DIR}/"

# Tempest Dashboard 0.0.4, arm64 Linux release file.
# The release is immutable, so the URL and SHA-256 stay fixed.
TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.0.4/tempest-dashboard-0.0.4-linux-arm64.tar.gz"
TEMPEST_SHA256="5b4156611318ac3f05a6a32e13d6144ece8a97fc88a15db0f659136fee9207cd"

curl -fsSL --retry 3 -o "${SETUP_DIR}/tempest-dashboard.tar.gz" "${TEMPEST_URL}"
echo "${TEMPEST_SHA256}  ${SETUP_DIR}/tempest-dashboard.tar.gz" | sha256sum -c -
