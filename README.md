# NekRS_geo_install

# Проверка сервера перед установкой nekRS с CUDA

Если сервер входит в кластер, выполняйте команды на вычислительном узле с выделенной NVIDIA GPU, а не на узле входа.

## 1. Операционная система

```bash
cat /etc/os-release
```

## 2. Видеокарта, драйвер и CUDA Toolkit

```bash
nvidia-smi --query-gpu=name,driver_version,compute_cap --format=csv
nvcc --version
```

Первая команда показывает модель GPU, версию драйвера и вычислительную архитектуру. Вторая показывает версию установленного CUDA Toolkit.

## 3. Компилятор, CMake и MPI

```bash
g++ --version
cmake --version
mpirun --version
```

## 4. Свободное место

```bash
df -h "$HOME" /tmp
```

## 5. Доступные модули окружения

```bash
type module >/dev/null 2>&1 && module -t avail 2>&1 | grep -Ei 'cuda|gcc|mpi|cmake'
```

Если команда вроде `nvcc` не найдена, сначала проверьте список модулей: нужная версия может быть установлена, но ещё не загружена.
