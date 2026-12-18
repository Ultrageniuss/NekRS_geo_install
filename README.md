# NekRS_geo_install

cat /etc/os-release
nvidia-smi --query-gpu=name,driver_version,compute_cap --format=csv
nvcc --version
g++ --version
cmake --version
mpirun --version
df -h "$HOME" /tmp
type module >/dev/null 2>&1 && module -t avail 2>&1 | grep -Ei 'cuda|gcc|mpi|cmake'
