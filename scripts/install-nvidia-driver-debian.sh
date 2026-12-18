#!/usr/bin/env bash
# Driver provisioning for Debian 12/13 amd64. No repository edits or reboots.
set -euo pipefail

apply=0
allow_upgrade=0
min_driver=
die() { printf 'Ошибка: %s\n' "$*" >&2; exit 1; }
usage() {
  cat <<'HELP'
Использование: bash install-nvidia-driver-debian.sh [параметры]
  --apply               Установить драйвер. Без флага только проверка и план.
  --min-driver ВЕРСИЯ    Не ставить пакет с версией ниже указанной.
  --allow-upgrade        С --apply разрешить обновить работающий драйвер,
                         только если он ниже --min-driver.
  -h, --help             Показать справку.
Скрипт не меняет APT-репозитории, Secure Boot и не перезагружает ПК.
HELP
}
while (( $# )); do
  case $1 in
    --apply) apply=1; shift ;;
    --allow-upgrade) allow_upgrade=1; shift ;;
    --min-driver) (( $# > 1 )) || die "укажите версию после --min-driver"; min_driver=$2; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) die "неизвестный параметр: $1" ;;
  esac
done
[[ -z $min_driver || $min_driver =~ ^[0-9]+(\.[0-9]+)+$ ]] || die "некорректная минимальная версия"
(( ! allow_upgrade )) || [[ -n $min_driver ]] || die "--allow-upgrade требует --min-driver"
. /etc/os-release
[[ $ID == debian && ( ${VERSION_ID:-} == 12 || ${VERSION_ID:-} == 13 ) &&
   $(dpkg --print-architecture) == amd64 ]] || die "поддерживаются Debian 12 и 13, amd64"
printf '%s; ядро %s\n' "$PRETTY_NAME" "$(uname -r)"

if command -v nvidia-smi >/dev/null 2>&1 &&
   running=$(nvidia-smi --query-gpu=driver_version --format=csv,noheader 2>/dev/null) &&
   [[ -n $running ]]; then
  running=$(printf '%s\n' "$running" | sed -n '1p')
  nvidia-smi -L
  printf 'Драйвер NVIDIA уже работает: %s\n' "$running"
  if [[ -z $min_driver ]] || dpkg --compare-versions "$running" ge "$min_driver"; then
    echo 'Установка не нужна.'
    exit 0
  fi
  (( allow_upgrade )) ||
    die "драйвер ниже $min_driver. Не меняю работающий драйвер без --allow-upgrade."
fi

gpu_present() {
  local d vendor cls
  if command -v lspci >/dev/null 2>&1 &&
     lspci -Dn -d 10de: | grep -E '[[:space:]]03[[:xdigit:]]{2}:' >/dev/null; then
    return 0
  fi
  for d in /sys/bus/pci/devices/*; do
    [[ -r $d/vendor && -r $d/class ]] || continue
    read -r vendor < "$d/vendor"
    read -r cls < "$d/class"
    [[ $vendor == 0x10de && $cls == 0x03* ]] && return 0
  done
  return 1
}
gpu_present || die "не обнаружена NVIDIA GPU. Если это VM, проверьте проброс PCI."
if command -v lspci >/dev/null 2>&1; then lspci -nn -d 10de:; fi
if command -v mokutil >/dev/null 2>&1; then mokutil --sb-state || true; fi

headers="linux-headers-$(uname -r)"
root=()
if (( apply && EUID != 0 )); then
  command -v sudo >/dev/null || die "для установки нужны sudo или root"
  root=(sudo)
fi
if (( apply )); then "${root[@]}" apt-get update; fi

candidate() { LC_ALL=C apt-cache policy "$1" | awk '/Candidate:/ {print $2; exit}'; }
driver_candidate=$(candidate nvidia-driver)
[[ -n $driver_candidate && $driver_candidate != '(none)' ]] ||
  die 'APT не видит nvidia-driver. Проверьте non-free в официальных источниках Debian и обновите индексы APT. Скрипт не правит источники.'
if [[ -n $min_driver ]] &&
   ! dpkg --compare-versions "${driver_candidate#*:}" ge "$min_driver"; then
  die "APT предлагает $driver_candidate, ниже $min_driver. Нужен заранее выбранный совместимый источник драйвера; скрипт его не добавляет."
fi
headers_candidate=$(candidate "$headers")
if ! dpkg-query -W -f='${Status}\n' "$headers" 2>/dev/null | grep -Fxq 'install ok installed'; then
  [[ -n $headers_candidate && $headers_candidate != '(none)' ]] ||
    die "APT не видит $headers. Нужны заголовки именно работающего ядра."
fi

packs=("nvidia-driver=$driver_candidate" dkms "$headers")
printf 'План: apt-get --no-remove install'; printf ' %q' "${packs[@]}"; printf '\n'
if (( ! apply )); then
  echo 'Проверка плана APT без установки:'
  apt-get -s --no-remove install "${packs[@]}"
  echo 'Если план устраивает, повторите запуск с --apply.'
  exit 0
fi

if ! command -v nvidia-detect >/dev/null 2>&1; then
  "${root[@]}" apt-get --no-remove install nvidia-detect
fi
if ! detected=$(LC_ALL=C nvidia-detect 2>&1); then
  printf '%s\n' "$detected" >&2
  die 'nvidia-detect не смог рекомендовать драйвер.'
fi
printf '%s\n' "$detected"
printf '%s\n' "$detected" | grep -E '^[[:space:]]*nvidia-driver[[:space:]]*$' >/dev/null ||
  die 'nvidia-detect не подтвердил обычный nvidia-driver. Для этой GPU нужен отдельный выбор ветки драйвера.'
"${root[@]}" apt-get --no-remove install "${packs[@]}"
printf 'Пакеты установлены. Перезагрузите ПК в удобный момент и проверьте nvidia-smi.\n'
printf 'Если включён Secure Boot, для загрузки DKMS-модуля может потребоваться подтверждение ключа MOK.\n'
