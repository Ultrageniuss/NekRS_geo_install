# NekRS_geo_install

![nekRS — баннер проекта с линиями тока](assets/readme-banner.svg)

## Подготовка Debian 12/13 (amd64)

Скрипты ниже по умолчанию показывают план. Только `--apply` обновляет индексы APT и устанавливает пакеты.

### Драйвер NVIDIA

Если `nvidia-smi` уже работает и версия подходит, ничего переустанавливать не надо. Для Docker-образа из ветки `docker` используйте **570.124.06** как консервативный ориентир для CUDA 12.8 Update 1, а не как универсальное требование для любой CUDA.

```bash
bash scripts/install-nvidia-driver-debian.sh --min-driver 570.124.06
bash scripts/install-nvidia-driver-debian.sh --min-driver 570.124.06 --apply
```

Скрипт проверяет наличие NVIDIA GPU, доступные пакеты и заголовки ядра, а перед установкой драйвера сверяет рекомендацию `nvidia-detect`. Если APT не предлагает совместимый пакет, он остановится: подберите подходящий источник по [инструкции NVIDIA для Debian](https://docs.nvidia.com/datacenter/tesla/driver-installation-guide/latest/debian.html). Не добавляйте репозитории другого выпуска Debian. Скрипт не меняет APT-источники, не отключает Secure Boot и не перезагружает ПК. Уже работающий драйвер не обновляется без явного `--allow-upgrade` и минимальной версии. После установки запланируйте перезагрузку и проверьте `nvidia-smi`.

Для Docker на хосте дополнительно нужен [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html); этот скрипт устанавливает только драйвер и его зависимости.

### Математические библиотеки

```bash
bash scripts/install-math-libs-debian.sh --full
bash scripts/install-math-libs-debian.sh --full --apply
```

- По умолчанию: BLAS, LAPACK/LAPACKE, OpenBLAS, FFTW, GSL, Eigen.
- `--mpi`: добавляет Open MPI, FFTW MPI и ScaLAPACK.
- `--full`: дополнительно HYPRE, METIS, MUMPS и HDF5 с Open MPI.

Это системные библиотеки для научных программ. Обычная сборка nekRS использует свои зависимости, а Docker-образ не использует математические библиотеки хоста. CUDA-библиотеки вроде cuBLAS сюда не входят.

---

# Проверка ПК перед установкой nekRS с CUDA

## 1. Операционная система

```bash
cat /etc/os-release
getconf GNU_LIBC_VERSION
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


## Если `nvcc` не компилирует тест

На проверенном Debian 13 с glibc 2.41 обычный архив CUDA Toolkit 12.8 конфликтует с системными заголовками (`sinpi` / `cospi`). CUDA 13.1.1 + GCC 14.2 на этом окружении прошли пробную компиляцию и сборку OCCA, но выбор версии для другого ПК зависит от модели GPU и драйвера. Не меняй системную glibc ради установки. Если подходящий CUDA Toolkit уже установлен отдельно, укажи его через `--cuda-home`.

В [архиве установщика](nekrs-installer-cpu-cuda.zip) есть диагностика этого конфликта до долгой сборки nekRS. [Поддерживаемые дистрибутивы и компиляторы CUDA 13.1](https://docs.nvidia.com/cuda/archive/13.1.1/cuda-installation-guide-linux/index.html).
