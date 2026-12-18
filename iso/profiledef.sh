#!/usr/bin/env bash
# shellcheck disable=SC2034
_nuka_profile_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_nuka_ver="0.2.0"
if [[ -f "${_nuka_profile_dir}/../VERSION" ]]; then
  _nuka_ver="$(tr -d ' \r\n' < "${_nuka_profile_dir}/../VERSION")"
fi
iso_name="nukaos"
iso_label="NUKAOS_${_nuka_ver//./_}"
iso_publisher="NukaOS <https://github.com/kry4r/NukaOS>"
iso_application="NukaOS ${_nuka_ver} Live/Install Media"
iso_version="${NUKA_ISO_VERSION:-${_nuka_ver}}-$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y%m%d)"
install_dir="nuka"
buildmodes=('iso')
bootmodes=('uefi.systemd-boot')
arch="x86_64"
pacman_conf="pacman.conf"
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '15' '-b' '1M')
bootstrap_tarball_compression=('zstd' '-c' '-T0' '--auto-threads=logical' '--long' '-19')
file_permissions=(
  ["/etc/shadow"]="0:0:400"
  ["/usr/local/bin/nuka-live-entry"]="0:0:755"
)
