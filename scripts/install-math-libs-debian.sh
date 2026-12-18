#!/usr/bin/env bash
# Optional system libraries for scientific computing on Debian.
set -euo pipefail

apply=0
preset=core
usage() {
  cat <<'HELP'
Использование: bash install-math-libs-debian.sh [параметры]
  --apply       Установить пакеты. Без флага только план APT.
  --mpi         Добавить Open MPI, FFTW MPI и ScaLAPACK.
  --full        Также добавить HYPRE, METIS, MUMPS и HDF5 с Open MPI.
  -h, --help    Показать справку.
Не требуется для обычной сборки nekRS или Docker: они собирают свои зависимости.
HELP
}
while (( $# )); do
  case $1 in
    --apply) apply=1 ;;
    --mpi) [[ $preset == full ]] || preset=mpi ;;
    --full) preset=full ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'Неизвестный параметр: %s\n' "$1" >&2; exit 1 ;;
  esac
  shift
done
. /etc/os-release
if [[ $ID != debian || ( ${VERSION_ID:-} != 12 && ${VERSION_ID:-} != 13 ) ]]; then
  echo 'Поддерживаются Debian 12 и 13.' >&2
  exit 1
fi

packs=(libblas-dev liblapack-dev liblapacke-dev libopenblas-dev libfftw3-dev libgsl-dev libeigen3-dev)
if [[ $preset != core ]]; then packs+=(openmpi-bin libopenmpi-dev libfftw3-mpi-dev libscalapack-openmpi-dev); fi
if [[ $preset == full ]]; then packs+=(libhypre-dev libmetis-dev libmumps-dev libhdf5-openmpi-dev); fi

printf 'Debian: %s. Набор: %s\n' "$PRETTY_NAME" "$preset"
printf 'План: apt-get --no-remove install'; printf ' %q' "${packs[@]}"; printf '\n'
if (( ! apply )); then
  apt-get -s --no-remove install "${packs[@]}"
  echo 'Если план устраивает, повторите запуск с --apply.'
  exit 0
fi
root=()
if (( EUID != 0 )); then
  command -v sudo >/dev/null || { echo 'Для установки нужны sudo или root.' >&2; exit 1; }
  root=(sudo)
fi
"${root[@]}" apt-get update
"${root[@]}" apt-get --no-remove install "${packs[@]}"
echo 'Математические библиотеки установлены.'
