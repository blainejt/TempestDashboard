#!/bin/bash -e
# FB Changed (20261218): created this host-side stage step. It copies the
# helper files into the image and downloads the published Tempest Dashboard
# arm64 release file. A wrong checksum stops the build.

SETUP_DIR="${ROOTFS_DIR}/opt/sd-image-setup"
install -d -m 755 "${SETUP_DIR}"
cp -a files/. "${SETUP_DIR}/"

# FB Changed (20261220): the stage uses the published 0.0.5 arm64 file and
# its SHA-256 now. The old lines are kept, commented, for history.
# FB Changed (20261222): the stage uses the published 0.5.0 arm64 file and
# its SHA-256 now. The old lines are kept, commented, for history.
# FB Changed (20261222): the stage uses the published 0.5.1 arm64 file and
# its SHA-256 now. The old lines are kept, commented, for history.
# FB Changed (20261222): the stage uses the published 0.6.0 arm64 file and
# its SHA-256 now. The old lines are kept, commented, for history.
# FB Changed (20261222): the stage uses the published 0.6.1 arm64 file and
# its SHA-256 now. The old lines are kept, commented, for history.
# FB Changed (20261223): the stage uses the published 0.6.2 arm64 file and
# its SHA-256 now. The old lines are kept, commented, for history.
# FB Changed (20261223): the stage uses the published 0.6.3 arm64 file and
# its SHA-256 now. The old lines are kept, commented, for history.
# FB Changed (20261224): the stage uses the published 0.6.4 arm64 file and
# its SHA-256 now. The old lines are kept, commented, for history.
# FB Changed (20261224): the stage uses the published 0.6.5 arm64 file and
# its SHA-256 now. The old lines are kept, commented, for history.
# FB Changed (20261224): the stage uses the published 0.6.6 arm64 file and
# its SHA-256 now. The old lines are kept, commented, for history.
# FB Changed (20261224): the stage uses the published 0.6.7 arm64 file and
# its SHA-256 now. The old lines are kept, commented, for history.
# FB Changed (20261225): the stage uses the published 0.7.0 arm64 file and
# its SHA-256 now. The old lines are kept, commented, for history.
# FB Changed (20261225): the stage uses the published 0.7.1 arm64 file and
# its SHA-256 now. The old lines are kept, commented, for history.
# Tempest Dashboard 0.0.4, arm64 Linux release file.
# The release is immutable, so the URL and SHA-256 stay fixed.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.0.4/tempest-dashboard-0.0.4-linux-arm64.tar.gz"
# TEMPEST_SHA256="5b4156611318ac3f05a6a32e13d6144ece8a97fc88a15db0f659136fee9207cd"
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.0.5/tempest-dashboard-0.0.5-linux-arm64.tar.gz"
# TEMPEST_SHA256="14cdab3a84c9b8fcfedcb03f7e2cf73eef6a2d3ec7ad6a324872d077e78488f5"
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.5.0/tempest-dashboard-0.5.0-linux-arm64.tar.gz"
# TEMPEST_SHA256="a53e22d03a23b37ed6a9afa43b0fd69f2cd7ec4519a58934ab1e4dcf6e6ba88b"
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.5.1/tempest-dashboard-0.5.1-linux-arm64.tar.gz"
# TEMPEST_SHA256="5110ce8315f1058703689b4741b869f71b2a09076165f915c39c69dfd4c3858b"
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.6.0/tempest-dashboard-0.6.0-linux-arm64.tar.gz"
# TEMPEST_SHA256="3cdc9598ae7b540e9db0842e81f019ef94e5435cf88de165e4cdf06c1a9ef2eb"
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.6.1/tempest-dashboard-0.6.1-linux-arm64.tar.gz"
# TEMPEST_SHA256="bbef09c7391de0ff5dc8c7e247019251ec76d6bfb7f4e63c35d8b3ea8f709c1e"
# FB Changed (20261223): the stage now uses the published 0.6.3 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.6.2/tempest-dashboard-0.6.2-linux-arm64.tar.gz"
# TEMPEST_SHA256="00ef1b92ca9739ff796d75c0945e685cc3e3d040ea9a08e2031741eb3b695152"
# FB Changed (20261224): the stage now uses the published 0.6.4 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.6.3/tempest-dashboard-0.6.3-linux-arm64.tar.gz"
# TEMPEST_SHA256="78fabf8dca9ff5eb6ce1224650f28f35ef55a933bfb0122fc685d7580b68d83c"
# FB Changed (20261224): the stage now uses the published 0.6.5 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.6.4/tempest-dashboard-0.6.4-linux-arm64.tar.gz"
# TEMPEST_SHA256="333183eb8db45ad5c590d8c0dbf0b5d6a37e4b65b58f4e703d55647fcb7e2327"
# FB Changed (20261224): the stage now uses the published 0.6.6 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.6.5/tempest-dashboard-0.6.5-linux-arm64.tar.gz"
# TEMPEST_SHA256="f647420f50f0e2fc426f239a9a4e9a94277c399ff9337a4d764dd399a3a6a8f9"
# FB Changed (20261224): the stage now uses the published 0.6.7 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.6.6/tempest-dashboard-0.6.6-linux-arm64.tar.gz"
# TEMPEST_SHA256="6028f7f5ca2646c484aca8ca6f5e25a477475b5bb3d65c41c90fa2be0e632b46"
# FB Changed (20261225): the stage now uses the published 0.7.0 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.6.7/tempest-dashboard-0.6.7-linux-arm64.tar.gz"
# TEMPEST_SHA256="5b9a03d4b78add9fe258e32a315387a57cc91a54f36e0d3f89c33c8ff8a6a3cc"
# FB Changed (20261225): the stage now uses the published 0.7.1 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.7.0/tempest-dashboard-0.7.0-linux-arm64.tar.gz"
# TEMPEST_SHA256="c7ee72adc571d2b574ca0d3823db6c840438c92ebde92a03b46713b2f06dd9f2"
# FB Changed (20261225): the stage now uses the published 0.7.2 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.7.1/tempest-dashboard-0.7.1-linux-arm64.tar.gz"
# TEMPEST_SHA256="90cf6bdc88ca303f7774768321159e409bd3f6fc51b942e174e92ae1d675da17"
# FB Changed (20261225): the stage now uses the published 0.7.3 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.7.2/tempest-dashboard-0.7.2-linux-arm64.tar.gz"
# TEMPEST_SHA256="b88a28af96355198d27438b8a57169ddeea168bff6a82716cb114670ac089dd9"
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.7.3/tempest-dashboard-0.7.3-linux-arm64.tar.gz"
# TEMPEST_SHA256="b61c6be036d52db51f2b56f94bf0131c7b68051057e000179e4d263248eadf3d"
# FB Changed (20261225): the stage now uses the published 0.7.4 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.7.4/tempest-dashboard-0.7.4-linux-arm64.tar.gz"
# TEMPEST_SHA256="e7617ae76d4dee69e0e50894d2a58a0ec254b2e7fed7302884d448c19f89fcf5"
# FB Changed (20261227): the stage now uses the published 0.8.1 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.8.1/tempest-dashboard-0.8.1-linux-arm64.tar.gz"
# TEMPEST_SHA256="e445109914f85c3814e5dadeae4a6582f7d1173a21937b4ea670acc3f9512dd3"
# FB Changed (20261227): the stage now uses the published 0.8.2 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.8.2/tempest-dashboard-0.8.2-linux-arm64.tar.gz"
# TEMPEST_SHA256="f14ad0ef9a7ec7279b17eb661c7cf7f10e1df26da7cd0fac5bb2d8a0a3c333ca"
# FB Changed (20261228): the stage now uses the published 0.8.3 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.8.3/tempest-dashboard-0.8.3-linux-arm64.tar.gz"
# TEMPEST_SHA256="5dcc3b689dbceb01c2f9c381f5b1317fad4b7066fd0f32d5b71de4835fe8a07a"
# FB Changed (20261229): the stage now uses the published 0.8.4 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.8.4/tempest-dashboard-0.8.4-linux-arm64.tar.gz"
# TEMPEST_SHA256="c01f860f3135cabde76111f19ccf4aac82c86a2f0ab38d6dd7d7140a3510ef74"
# FB Changed (20261229): the stage now uses the published 0.8.5 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.8.5/tempest-dashboard-0.8.5-linux-arm64.tar.gz"
# TEMPEST_SHA256="e55454f08f0d8ac6db9ab28bc97e6f795dbfaa3784a97bdc9caca54fa6aa6a59"
# FB Changed (20261230): the stage now uses the published 0.8.6 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.8.6/tempest-dashboard-0.8.6-linux-arm64.tar.gz"
# TEMPEST_SHA256="15853dbb97a79d512e5fbcbc17e99b0ae8b31ee67f85dd0821d606c97eaf0176"
# FB Changed (20261230): the stage now uses the published 0.8.7 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.8.7/tempest-dashboard-0.8.7-linux-arm64.tar.gz"
# TEMPEST_SHA256="9ecdf74e807341aaf5035c0550c4cc62c3f1451816b50059ca0798684c036cb8"
# FB Changed (20261231): the stage now uses the published 0.8.8 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.8.8/tempest-dashboard-0.8.8-linux-arm64.tar.gz"
# TEMPEST_SHA256="564cb7caa0f8e11ac5099cba9431c57a99cf9b5931df30dc48d1bcc24b46fafa"
# FB Changed (20261231): the stage now uses the published 0.8.9 arm64 file and its SHA-256. The old lines are kept, commented, for history.
# TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.8.9/tempest-dashboard-0.8.9-linux-arm64.tar.gz"
# TEMPEST_SHA256="5aa740fccfeafd6a3fd03c612cb391058d48da7ddefe48a90c44b58a5b1f0fbc"
# FB Changed (20270101): the stage now uses the published 0.8.10 arm64 file and its SHA-256. The old lines are kept, commented, for history.
TEMPEST_URL="https://github.com/blainejt/TempestDashboard/releases/download/v0.8.10/tempest-dashboard-0.8.10-linux-arm64.tar.gz"
TEMPEST_SHA256="6b106bc5604a2eebf169433e4a6fd4cf4d1f4c559aac237963326591cdd7c608"

curl -fsSL --retry 3 -o "${SETUP_DIR}/tempest-dashboard.tar.gz" "${TEMPEST_URL}"
echo "${TEMPEST_SHA256}  ${SETUP_DIR}/tempest-dashboard.tar.gz" | sha256sum -c -
