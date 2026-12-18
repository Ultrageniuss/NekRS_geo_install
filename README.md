# NekRS_geo_install

![nekRS — баннер проекта с линиями тока](assets/readme-banner.svg)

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
