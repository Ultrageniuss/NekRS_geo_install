# NekRS_geo_install

![nekRS — баннер проекта с линиями тока](assets/readme-banner.svg)

## nekRS с CUDA в Docker (Linux x86_64)

Образ фиксирует Ubuntu 22.04, официальный CUDA Toolkit 12.8.1 и nekRS v26.0.
Версии GCC, glibc и MPI хоста не участвуют в сборке. На хосте нужны **NVIDIA GPU, совместимый драйвер, Docker и NVIDIA Container Toolkit**. Устанавливать CUDA Toolkit на хост не нужно.
Для этой сборки стартовый ориентир — драйвер **570.124.06 или новее**, указанный для CUDA 12.8 Update 1. Более старый драйвер не считается проверенным. См. [примечания NVIDIA](https://docs.nvidia.com/cuda/archive/12.8.1/cuda-toolkit-release-notes/index.html) и [настройку контейнерного рантайма NVIDIA](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html).

### 1. Проверить проброс NVIDIA

```bash
nvidia-smi
docker run --rm --gpus all ubuntu:22.04 nvidia-smi
```

Если вторая команда не видит GPU, сначала настрой NVIDIA Container Toolkit. Не меняй CUDA/GCC внутри образа, пока GPU не видна через Docker.

### 2. Собрать и запустить проверку nekRS

```bash
git clone --branch docker --single-branch https://github.com/Ultrageniuss/NekRS_geo_install.git NekRS_geo_install-docker
cd NekRS_geo_install-docker
docker build --platform linux/amd64 -t nekrs-cuda:26.0 .
mkdir -p nekrs-runs
docker run --rm --gpus all --user "$(id -u):$(id -g)" \
  -e HOME=/work -v "$PWD/nekrs-runs:/work" nekrs-cuda:26.0
```

Команду с `--user` запускай от обычного пользователя. По умолчанию контейнер выполняет два шага примера `channel` на одной GPU и сохраняет поля и `run.log` в `nekrs-runs/channel-cuda.*`. Проверяются режим CUDA, второй шаг и наличие поля. Первый запуск компилирует ядра и может занять несколько минут.

### 3. Запустить свой кейс

Из каталога, где лежат `mycase.par` и сетка:

```bash
docker run --rm --gpus all --user "$(id -u):$(id -g)" \
  -e HOME=/work -v "$PWD:/work" nekrs-cuda:26.0 \
  nrsmpi mycase 1 --backend cuda
```

Основные вычисления OCCA идут на GPU. Грубый решатель HYPRE остаётся на CPU; режимы, которые требуют HYPRE на GPU, не входят в этот образ. GPU-aware MPI выключен. Для первого прогона используй один MPI-процесс.

Компиляторы и CUDA Toolkit остаются в образе намеренно: nekRS компилирует ядра и пользовательский код при первом запуске кейса.

---

# Проверка ПК перед установкой nekRS с CUDA

## 1. Операционная система

```bash
cat /etc/os-release
```

## 2. Видеокарта, драйвер и CUDA Toolkit

```bash
nvidia-smi --query-gpu=name,driver_version,compute_cap --format=csv
nvcc --version
```

`nvidia-smi` показывает модель GPU, версию драйвера и вычислительную архитектуру. `nvcc --version` показывает версию CUDA Toolkit. Если `nvidia-smi` работает, а `nvcc` не найден, драйвер уже работает, но CUDA Toolkit либо не установлен, либо его нет в `PATH`.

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

Сохраните вывод всех команд, включая ошибки: по нему можно определить, что уже установлено и чего не хватает для сборки.
