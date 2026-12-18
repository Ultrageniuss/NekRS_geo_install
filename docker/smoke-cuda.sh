#!/usr/bin/env bash
set -euo pipefail

command -v nvidia-smi >/dev/null 2>&1 || {
  echo 'В контейнере нет nvidia-smi. Проверьте драйвер, NVIDIA Container Toolkit и --gpus.' >&2
  exit 1
}
nvidia-smi -L
case_dir=$(mktemp -d "$PWD/channel-cuda.XXXXXXXX")
cp -Lr "$NEKRS_HOME/examples/channel/." "$case_dir/"
cd -- "$case_dir"
sed -Ei 's/^[[:space:]]*numSteps[[:space:]]*=.*/numSteps = 2/; s/^[[:space:]]*checkpointInterval[[:space:]]*=.*/checkpointInterval = 2/' channel.par
grep -qx 'numSteps = 2' channel.par
export OMP_NUM_THREADS=1
mpirun -np 1 "$NEKRS_HOME/bin/nekrs" --setup channel.par --backend cuda 2>&1 | tee run.log
grep -aiE 'active occa mode:[[:space:]]*cuda([[:space:]]|$)' run.log >/dev/null
grep -aE '^step=[[:space:]]*2[[:space:]]+t=' run.log >/dev/null
test -s channel.nek5000
compgen -G 'channel*.f00000' >/dev/null
printf 'CUDA: два шага channel выполнены. Результаты и журнал: %s\n' "$case_dir"
