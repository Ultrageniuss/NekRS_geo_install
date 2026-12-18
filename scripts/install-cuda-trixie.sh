#!/usr/bin/env bash
# Install the NVIDIA driver and CUDA 13.1 on a Debian 13 (trixie) amd64 host.
set -euo pipefail
export LC_ALL=C

die() { printf 'Ошибка: %s\n' "$*" >&2; exit 1; }
say() { printf '%s\n' "$*"; }
usage() {
  cat <<'HELP'
Использование: bash install-cuda-trixie.sh [--apply]
  Без флагов: только план, без сети, sudo и изменений.
  --apply: подключить недостающие APT-источники, установить драйвер и CUDA.
  -h, --help: справка.
Поддерживаются Debian 13 (trixie) amd64 и NVIDIA GPU Turing или новее.
Скрипт не обновляет работающий драйвер, не отключает Secure Boot и не
перезагружает ПК. Повторите --apply после перезагрузки, если это указано.
HELP
}
apply=0
case $#:${1-} in
  0:) ;;
  1:--apply) apply=1 ;;
  1:--help|1:-h) usage; exit 0 ;;
  *) usage >&2; exit 2 ;;
esac

readonly cuda_url=https://developer.download.nvidia.com/compute/cuda/repos/debian13/x86_64
readonly cuda_package=cuda-toolkit-13-1 cuda_dir=/usr/local/cuda-13.1
readonly minimum_driver=590.48.01 minimum_toolkit=13.1.1
readonly key_sha=d0d4ef986a44400f9db33c600ef33a985175e7cc63d805a10e1839c7a1e78f5f
readonly debian_key=/usr/share/keyrings/debian-archive-keyring.gpg
readonly nvidia_key=/usr/share/keyrings/nekrs-cuda-archive-keyring.gpg

repo_targets() {
  apt-get indextargets --no-release-info --format '$(RELEASE)|$(COMPONENT)|$(ARCHITECTURE)|$(REPO_URI)' 'Identifier: Packages'
}
missing_components() {
  local targets=$1 suite=$2 component release section arch uri present
  for component in main contrib non-free non-free-firmware; do
    present=0
    while IFS='|' read -r release section arch uri; do
      [[ $release == "$suite" && $section == "$component" && $arch == amd64 ]] || continue
      case $uri in
        http://*/debian/|https://*/debian/|http://*/debian-security/|https://*/debian-security/|https://snapshot.debian.org/archive/debian/*|https://snapshot.debian.org/archive/debian-security/*) present=1; break ;;
      esac
    done <<< "$targets"
    (( present )) || printf '%s ' "$component"
  done
  return 0
}
has_nvidia_repo() {
  local release section arch uri
  while IFS='|' read -r release section arch uri; do
    [[ ${uri%/} == "$cuda_url" || ${uri%/} == "${cuda_url/https:/http:}" ]] && return 0
  done <<< "$1"
  return 1
}
# Use the version offered specifically by the NVIDIA Debian 13 repository.
nvidia_version() {
  local versions version best=
  versions=$(apt-cache madison "$1" | awk -F '|' -v repo="$cuda_url" '
    {
      split($3, src, " "); sub(/\/$/, "", src[1]); sub(/^http:/, "https:", src[1])
      if (src[1] == repo) {gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2}
    }')
  while read -r version; do
    [[ -n $version ]] || continue
    if [[ -z $best ]] || dpkg --compare-versions "$version" gt "$best"; then best=$version; fi
  done <<< "$versions"
  printf '%s\n' "$best"
}
installed() {
  [[ $(dpkg-query -W -f='${Status}' "$1" 2>/dev/null || true) == 'install ok installed' ]]
}
candidate() {
  apt-cache policy "$1" | awk '/Candidate:/ {print $2}'
}

download() {
  if command -v wget >/dev/null; then wget -q --timeout=45 -O "$2" "$1"
  else curl -fLSs --connect-timeout 30 -o "$2" "$1"; fi
}
gpu_matches_table() {
  local file=$1 id=$2 subvendor=$3 subdevice=$4
  awk -F '|' -v gpu="$id" -v ven="$subvendor" -v dev="$subdevice" '
    /^\|/ {
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", $3)
      n = split(tolower($3), a, /[[:space:]]+/)
      if (a[1] == gpu && (n == 1 || (n == 3 && a[2] == ven && a[3] == dev))) ok = 1
    }
    END {exit !ok}' "$file"
}
running_cuda_driver() {
  local info cc driver rest
  command -v nvidia-smi >/dev/null || return 1
  info=$(nvidia-smi --query-gpu=compute_cap,driver_version --format=csv,noheader,nounits 2>/dev/null) || return 1
  [[ -n $info ]] || return 1
  while IFS=', ' read -r cc driver rest; do
    [[ $cc =~ ^[0-9]+\.[0-9]+$ && $driver =~ ^[0-9]+(\.[0-9]+)+$ ]] ||
      die "nvidia-smi работает, но не удалось прочитать архитектуру и версию: $info"
    (( ${cc%.*} >= 8 || ( ${cc%.*} == 7 && ${cc#*.} >= 5 ) )) ||
      die "GPU с compute capability $cc не поддерживается CUDA 13.1 (нужна 7.5 или новее)."
    dpkg --compare-versions "$driver" ge "$minimum_driver" ||
      die "Работающий драйвер $driver ниже $minimum_driver. Не заменяю его автоматически."
  done <<< "$info"
  say "Работающий драйвер подходит: $info"
}
apt_update() { "${root[@]}" apt-get -o APT::Update::Error-Mode=any update; }
apt_install() {
  apt-get -s --no-remove install "$@" ||
    die 'APT не смог составить план без удаления пакетов. Система не изменена этой операцией.'
  "${root[@]}" apt-get --no-remove -y install "$@"
}
append_source() {
  local file=$1 n=0 target
  shift; target=$file
  while [[ -e $target || -L $target ]]; do
    n=$((n+1)); target=${file%.sources}-$n.sources
  done
  # noclobber also protects a file created between the test and the write.
  printf '%s\n' "$@" | "${root[@]}" bash -c 'umask 022; set -o noclobber; cat > "$1"' bash "$target"
  say "Добавлен $target"
}

# shellcheck source=/dev/null
. /etc/os-release
[[ ${ID:-} == debian && ${VERSION_ID:-} == 13 && ${VERSION_CODENAME:-} == trixie &&
   $(dpkg --print-architecture) == amd64 ]] || die 'Поддерживается только Debian 13 (trixie) amd64.'
kernel=$(uname -r)
say "Debian trixie amd64, ядро $kernel"

gpu_paths=()
for d in /sys/bus/pci/devices/*; do
  [[ -r $d/vendor && -r $d/class ]] || continue
  [[ $(cat "$d/vendor") == 0x10de && $(cat "$d/class") == 0x03* ]] || continue
  say "NVIDIA PCI ${d##*/} (10de:$(sed 's/^0x//' "$d/device"))"
  gpu_paths+=("$d")
done
(( ${#gpu_paths[@]} )) || die 'Не найдено NVIDIA GPU в PCI. Проверьте карту или проброс PCI.'
driver_working=0
if running_cuda_driver; then driver_working=1; fi

targets=$(repo_targets)
suites=(trixie trixie-updates trixie-security)
missing=()
for suite in "${suites[@]}"; do
  components=$(missing_components "$targets" "$suite")
  missing+=("$components")
  [[ -z $components ]] || say "Добавить Debian $suite: ${components% }"
done
need_repo=0
if ! has_nvidia_repo "$targets"; then
  need_repo=1
  say "Добавить официальный репозиторий NVIDIA: $cuda_url/"
fi
(( driver_working )) || say 'Установить nvidia-open после сверки PCI ID и заголовков ядра.'
say "Установить $cuda_package (не ниже $minimum_toolkit)."
if (( ! apply )); then
  say 'Это только план. Для выполнения повторите команду с --apply.'
  exit 0
fi

if (( ! driver_working )); then
  if [[ -x /usr/bin/nvidia-uninstall || -x /usr/local/bin/nvidia-uninstall ]] ||
     dpkg-query -W -f='${db:Status-Status} ${Package}\n' 'nvidia-*' 2>/dev/null |
       awk '$1 == "installed" && ($2 ~ /^nvidia-(driver|kernel|open|dkms)(-|$)/ || $2 == "nvidia-smi") {a=1} END{exit !a}'; then
    die 'Драйвер уже установлен, но nvidia-smi не работает. Если драйвер только что установлен, перезагрузитесь вручную. Иначе проверьте DKMS и Secure Boot; скрипт не будет менять существующий драйвер.'
  fi
fi
root=()
if (( EUID != 0 )); then
  command -v sudo >/dev/null || die 'Нужны sudo или root.'
  root=(sudo)
fi
[[ -r $debian_key ]] || die "Не найден официальный ключ Debian ($debian_key)."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT

for i in "${!suites[@]}"; do
  [[ -n ${missing[i]} ]] || continue
  suite=${suites[i]}
  # A signed HTTP mirror bootstraps ca-certificates even on a minimal Debian.
  uri=http://deb.debian.org/debian
  [[ $suite != trixie-security ]] || uri=http://deb.debian.org/debian-security
  append_source "/etc/apt/sources.list.d/nekrs-$suite.sources" \
    'Types: deb' "URIs: $uri" "Suites: $suite" "Components: ${missing[i]% }" \
    'Architectures: amd64' "Signed-By: $debian_key"
done

if [[ ! -s /etc/ssl/certs/ca-certificates.crt ]] ||
   { ! command -v wget >/dev/null && ! command -v curl >/dev/null; }; then
  apt_update
  apt_install ca-certificates wget
fi
if (( need_repo )); then
  download "$cuda_url/cuda-keyring_1.1-1_all.deb" "$tmp/cuda-keyring.deb" ||
    die 'Не удалось скачать ключ NVIDIA. Проверьте доступ к интернету и часы ПК.'
  printf '%s  %s\n' "$key_sha" "$tmp/cuda-keyring.deb" | sha256sum --check --status ||
    die 'Контрольная сумма пакета ключа NVIDIA не совпала. Репозиторий не добавлен.'
  # Extract only the bundled key, without running vendor maintainer scripts.
  dpkg-deb -x "$tmp/cuda-keyring.deb" "$tmp/key"
  key_file=$tmp/key/usr/share/keyrings/cuda-archive-keyring.gpg
  [[ -s $key_file ]] || die 'Ожидаемый ключ не найден в пакете NVIDIA.'
  if [[ -e $nvidia_key || -L $nvidia_key ]]; then
    cmp -s "$key_file" "$nvidia_key" || die "Существует другой ключ в $nvidia_key; не перезаписываю."
  else
    "${root[@]}" bash -c 'umask 022; set -o noclobber; cat > "$2" < "$1"' bash "$key_file" "$nvidia_key"
  fi
  append_source /etc/apt/sources.list.d/nekrs-cuda-debian13.sources \
    'Types: deb' "URIs: $cuda_url/" 'Suites: /' 'Architectures: amd64' "Signed-By: $nvidia_key"
fi
apt_update

toolkit=$(nvidia_version "$cuda_package")
[[ -n $toolkit ]] && dpkg --compare-versions "${toolkit#*:}" ge "$minimum_toolkit" ||
  die "Репозиторий NVIDIA не предлагает $cuda_package версии $minimum_toolkit или новее."
if (( ! driver_working )); then
  driver=$(nvidia_version nvidia-open)
  upstream=${driver#*:}; upstream=${upstream%%-*}
  [[ $upstream =~ ^[0-9]+(\.[0-9]+)+$ ]] && dpkg --compare-versions "$upstream" ge "$minimum_driver" ||
    die "Репозиторий NVIDIA не предлагает nvidia-open версии $minimum_driver или новее."
  table=https://raw.githubusercontent.com/NVIDIA/open-gpu-kernel-modules/$upstream/README.md
  download "$table" "$tmp/driver-readme" ||
    die "Не удалось получить список поддерживаемых карт NVIDIA для $upstream. Драйвер не установлен."
  for d in "${gpu_paths[@]}"; do
    id=$(cat "$d/device"); subvendor=$(cat "$d/subsystem_vendor"); subdevice=$(cat "$d/subsystem_device")
    gpu_matches_table "$tmp/driver-readme" "${id#0x}" "${subvendor#0x}" "${subdevice#0x}" ||
      die "NVIDIA PCI ${d##*/} ($id) не подтверждена в списке nvidia-open $upstream; драйвер не установлен."
  done
  headers=linux-headers-$kernel
  headers_candidate=$(candidate "$headers")
  if ! installed "$headers" && [[ -z $headers_candidate || $headers_candidate == '(none)' ]]; then
    [[ $kernel =~ ^[0-9].*-amd64$ && $kernel != *-cloud-amd64 && $kernel != *-rt-amd64 ]] ||
      die "Нет $headers. Для нестандартного ядра установите точные заголовки вручную."
    say "APT не находит $headers; сначала установлю актуальное стандартное ядро Debian и его заголовки."
    apt_install linux-image-amd64 linux-headers-amd64
    say 'Проверьте доступность нового ядра в загрузчике. Перезагрузитесь вручную в новое ядро и повторите --apply.'
    exit 0
  fi
  apt_install "$headers" "nvidia-open=$driver"
  say 'Драйвер установлен. Перезагрузитесь вручную и повторите --apply, чтобы пройти проверку nvidia-smi и установить CUDA.'
  say 'При включённом Secure Boot может потребоваться зарегистрировать ключ MOK, которым подписан модуль DKMS. Не отключайте Secure Boot.'
  exit 0
fi

if [[ -x $cuda_dir/bin/nvcc ]] && installed "$cuda_package" &&
   have=$(dpkg-query -W -f='${Version}' "$cuda_package") &&
   dpkg --compare-versions "${have#*:}" ge "$minimum_toolkit" &&
   installed gcc-14 && installed g++-14; then
  say 'Совместимый CUDA Toolkit из нужной ветки уже установлен.'
else
  apt_install "$cuda_package=$toolkit" gcc-14 g++-14
fi
nvidia-smi -L
"$cuda_dir/bin/nvcc" --version
say "Готово. Для nekRS укажите --cuda-home $cuda_dir."
