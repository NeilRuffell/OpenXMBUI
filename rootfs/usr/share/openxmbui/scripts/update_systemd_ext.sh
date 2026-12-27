#!/bin/bash
set -ex

cd ~/.var/lib/extensions
rm -rf openxmbui-root
rm -rf openxmbui.raw.updated

echo "Extracting extension"
unsquashfs -no-xattrs -d openxmbui-root openxmbui.raw

# Check the OS version
OS_ID=$(grep '^ID=' /etc/os-release)
OS_VERSION=$(grep '^VERSION_ID=' /etc/os-release)

# Check the extension version
EXT_ID=$(grep '^ID=' openxmbui-root/usr/lib/extension-release.d/extension-release.openxmbui)
EXT_VERSION=$(grep '^VERSION_ID=' openxmbui-root/usr/lib/extension-release.d/extension-release.openxmbui)

echo "Details:"
echo "  ${OS_ID}"
echo "  ${OS_VERSION}"
echo "  ${EXT_ID}"
echo "  ${EXT_VERSION}"
if [[ "${OS_ID}" == "${EXT_ID}" && "${OS_VERSION}" == "${EXT_VERSION}" ]]; then
  echo "Extension is already up-to-date"
  rm -rf openxmbui-root
  exit 0
fi

echo "Extension version does not match OS version. Updating extension."
echo "${OS_ID}" >openxmbui-root/usr/lib/extension-release.d/extension-release.openxmbui
echo "${OS_VERSION}" >>openxmbui-root/usr/lib/extension-release.d/extension-release.openxmbui
mksquashfs openxmbui-root openxmbui.raw.updated
mv openxmbui.raw.updated openxmbui.raw
rm -rf openxmbui-root
