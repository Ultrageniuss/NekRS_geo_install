# NekRS_geo_install

![nekRS — баннер проекта с линиями тока](assets/readme-banner.svg)

## Быстрый старт: NVIDIA и CUDA на Debian 13 Trixie (amd64)

Для ПК с поддерживаемой NVIDIA поколения Turing или новее. Нужен интернет и доступ к `sudo`. Скрипт ставит драйвер и CUDA Toolkit; сам nekRS собирается отдельной командой ниже.

Если на почти чистом Debian APT пишет «Невозможно найти пакет git», сначала [скачайте сам скрипт](https://raw.githubusercontent.com/Ultrageniuss/NekRS_geo_install/main/scripts/install-cuda-trixie.sh) через браузер (сохраните как `install-cuda-trixie.sh`) или перенесите его с флешки. Откройте терминал в папке с файлом и запустите:

```bash
bash install-cuda-trixie.sh
bash install-cuda-trixie.sh --apply
```

Если репозиторий уже скачан, используйте те же команды с путём `scripts/install-cuda-trixie.sh` из его корня. Первая команда показывает план без установки. Вторая добавляет недостающие источники Debian (основной, обновления, безопасность) и официальный репозиторий NVIDIA для Debian 13 с ключом, устанавливает открытый драйвер NVIDIA при необходимости и Toolkit ветки **CUDA 13.1**, когда драйвер уже работает. Уже настроенные источники не перезаписываются. Скрипт не отключает Secure Boot, не перезагружает ПК и не заменяет автоматически уже установленный несовместимый драйвер.

Если скрипт попросит перезагрузку, сохраните работу, перезагрузите ПК вручную и повторите команду с `--apply`. Если для запущенного ядра больше нет пакета заголовков, скрипт сначала поставит новое ядро с подходящими заголовками. Тогда могут потребоваться две перезагрузки: после ядра и после драйвера. Затем проверьте драйвер и компилятор:

```bash
nvidia-smi -L
/usr/local/cuda-13.1/bin/nvcc --version
```

Дальше [установите Git и unzip и скачайте репозиторий](#1-скачать-репозиторий-и-проверить-сервер), если ещё не сделали этого. После этого переходите к [сборке nekRS](#4-распаковать-и-запустить-установщик). Для первого расчёта не пропускайте тест `channel`: именно он проверяет, что nekRS действительно считает на вашей видеокарте.

## Установка nekRS с NVIDIA CUDA на Debian 12/13 (amd64)

Это установка **без Docker**: nekRS собирается в домашний каталог. Нужны NVIDIA GPU, рабочий драйвер и совместимый CUDA Toolkit на самом Debian. Для варианта без тулкита на хосте см. [отдельную инструкцию Docker](https://github.com/Ultrageniuss/NekRS_geo_install/tree/docker#readme).

### 1. Скачать репозиторий и проверить сервер

От обычного пользователя установите Git и unzip, если их ещё нет (без sudo попросите администратора):

```bash
sudo apt update
sudo apt install git unzip
```

```bash
git clone --branch main --single-branch https://github.com/Ultrageniuss/NekRS_geo_install.git
cd NekRS_geo_install
cat /etc/os-release
uname -m
getconf GNU_LIBC_VERSION
nvidia-smi --query-gpu=name,driver_version,compute_cap --format=csv
df -h "$HOME" /tmp
```

Если репозиторий уже скачан, используйте его каталог вместо повторного клонирования. Для сборки нужны доступ к интернету и место для исходников, тулкита и временных файлов.

### 2. Проверить или установить драйвер

```bash
nvidia-smi -L
```

Если команда показывает нужную карту и драйвер совместим с выбранным Toolkit, ничего переустанавливать не надо. Если драйвера нет, запустите [скрипт подготовки Debian](scripts/install-nvidia-driver-debian.sh) сначала в режиме предпросмотра, а затем с `--apply`. Команды и ограничения описаны в [разделе про драйвер](#драйвер-nvidia). После установки перезагрузите сервер **в согласованное окно**, снова войдите и повторите `nvidia-smi -L`. Не запускайте долгую сборку, пока команда не показывает GPU.

### 3. Выбрать CUDA Toolkit и компилятор

```bash
nvcc --version
g++ --version
```

Не путайте поле `CUDA Version` в `nvidia-smi` с установленным тулкитом: версию тулкита показывает `nvcc`. Если совместимый Toolkit уже установлен, используйте его. Установщик требует Toolkit **от 12.0**; это нижняя граница, а не гарантия совместимости с конкретной картой или Debian.

| Система | С чего начать, если Toolkit не установлен |
| --- | --- |
| Debian 12 | [CUDA 12.8.1 для Debian 12](https://docs.nvidia.com/cuda/archive/12.8.1/cuda-installation-guide-linux/index.html), ориентир по драйверу для этой версии [570.124.06](https://docs.nvidia.com/cuda/archive/12.8.1/cuda-toolkit-release-notes/index.html). |
| Debian 13 | [CUDA 13.1.1 для Debian 13](https://docs.nvidia.com/cuda/archive/13.1.1/cuda-installation-guide-linux/index.html) с GCC/G++ 14, если поддерживается карта (Turing или новее) и драйвер подходит. Ориентир по драйверу для этой версии [590.48.01](https://docs.nvidia.com/cuda/archive/13.1.1/cuda-toolkit-release-notes/index.html). Для более старых GPU не выбирайте CUDA 13 автоматически. |

В инструкции NVIDIA выберите репозиторий **своего выпуска Debian**. После его настройки проверьте кандидата через `apt-cache policy cuda-toolkit-12-8` или `apt-cache policy cuda-toolkit-13-1` и установите только выбранный пакет: `sudo apt install cuda-toolkit-12-8` **или** `sudo apt install cuda-toolkit-13-1`. Метапакет `cuda` здесь не нужен: он может переустановить драйвер. Для точного воспроизведения версии 12.8.1 или 13.1.1 используйте соответствующий локальный репозиторий NVIDIA либо сверяйте версию пакета: имя пакета фиксирует ветку, а не патч.

На Debian 13 с glibc 2.41 CUDA 12.8 давала конфликт заголовков `sinpi`/`cospi`. На тестовой машине CUDA 13.1.1 с GCC 14.2 прошла пробную компиляцию и сборку OCCA, но без запуска на реальной видеокарте. Не меняйте системную glibc ради установки. Если драйвер слишком стар или карта не поддерживается выбранной версией, сначала подберите совместимую связку; сам скрипт не исправит несовместимость.

### 4. Распаковать и запустить установщик

Из корня репозитория:

```bash
unzip nekrs-installer-cpu-cuda.zip -d nekrs-installer
cd nekrs-installer
bash install-nekrs.sh --help
```

Если рабочий `nvcc` уже в `PATH`:

```bash
bash install-nekrs.sh --backend cuda
```

Если нужно выбрать конкретный Toolkit, вместо предыдущей команды укажите **его каталог**, а не путь к файлу `nvcc`:

```bash
# Пример для Debian 13. На Debian 12 замените путь на установленный, например /usr/local/cuda-12.8.
bash install-nekrs.sh --backend cuda --cuda-home /usr/local/cuda-13.1
```

Скрипт редактировать не нужно. Запускайте **без sudo**: APT попросит права сам, если не хватает Git, wget, GCC/G++, GFortran, Make, CMake (нужен ≥ 3.21) или Open MPI. Если всё уже поставил администратор, добавьте `--skip-deps`, чтобы скрипт не вызывал APT. Для CUDA используйте явный `--backend cuda`, чтобы не получить CPU-сборку незаметно.

Скрипт сначала компилирует **и запускает** маленькое ядро CUDA. Только затем скачивает и собирает nekRS v26.0. Сборка использует две параллельные задачи по умолчанию; больше можно указать через `--jobs N`. Результат по умолчанию лежит в `~/.local/nekrs-cuda`. Если этот каталог уже существует, скрипт его не перезапишет: для повторной установки задайте другой, ещё не созданный абсолютный путь через `--prefix`.

### 5. Убедиться, что расчёт идёт на GPU

При обычной установке скрипт сам выполняет два шага примера `channel` с одним MPI-процессом и явным `--backend cuda`. Не добавляйте `--skip-test` для первой установки. Признак успеха: сообщение `Тест channel: 2 шага выполнены`, а в `run.log` выбран CUDA и виден второй шаг. Путь к тесту скрипт напечатает: `~/nekrs-cases/channel-test.XXXXXXXX/`. Журнал сборки: `~/.cache/nekrs/build-v26.0.XXXXXXXX/install.log`.

Для своего кейса в новом терминале:

```bash
source "$HOME/.local/nekrs-cuda/nekrs-env.sh"
# Перейдите в каталог с mycase.par и сеткой.
nrsmpi mycase 1 --backend cuda
```

При нестандартном `--prefix` берите `nekrs-env.sh` из этого каталога. Скрипт не меняет `~/.bashrc`. Для первого прогона оставьте один MPI-процесс: основные ядра OCCA запускаются на GPU, HYPRE в этой сборке работает на CPU, GPU-aware MPI выключен.

**Что проверено:** [GitHub Actions](https://github.com/Ultrageniuss/NekRS_geo_install/actions/runs/50292087597) подтвердил сборку и CUDA-линковку **Docker-варианта**, не нативный запуск на GPU. Итоговый тест `channel` для нативной установки выполняется на вашем сервере.

## Скрипты подготовки Debian

Скрипты установки системных пакетов по умолчанию показывают план. Только `--apply` обновляет индексы APT и устанавливает пакеты.

### Драйвер NVIDIA

Если `nvidia-smi` уже работает и версия подходит, ничего переустанавливать не надо. Параметр `--min-driver` позволяет проверить нижний порог именно для выбранного Toolkit. Не используйте ориентир от Docker автоматически для нативного CUDA 13.1.

```bash
bash scripts/install-nvidia-driver-debian.sh
bash scripts/install-nvidia-driver-debian.sh --apply
```

Скрипт проверяет наличие NVIDIA GPU, доступные пакеты и заголовки ядра, а перед установкой драйвера сверяет рекомендацию `nvidia-detect`. Если APT не предлагает совместимый пакет, он остановится: подберите подходящий источник по [инструкции NVIDIA для Debian](https://docs.nvidia.com/datacenter/tesla/driver-installation-guide/latest/debian.html). Не добавляйте репозитории другого выпуска Debian. Скрипт не меняет APT-источники, не отключает Secure Boot и не перезагружает сервер. Если включён Secure Boot, для модуля DKMS может потребоваться регистрация ключа MOK по процедуре Debian; не отключайте защиту ради установки. Уже работающий драйвер не обновляется без явного `--allow-upgrade` и минимальной версии. После установки запланируйте перезагрузку и проверьте `nvidia-smi`.

Для Docker на хосте дополнительно нужен [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html); этот скрипт устанавливает только драйвер и его зависимости.

### Научные библиотеки Python

Для численных вычислений и постобработки: NumPy, SciPy, SymPy, Matplotlib, pandas, h5py и meshio.
Это отдельное окружение, не часть сборки nekRS или CUDA. [Виртуальное окружение Python](https://docs.python.org/3/library/venv.html) не меняет системные пакеты.

```bash
# Только если Python или модуль venv ещё не установлены:
sudo apt install python3 python3-venv

# Из корня репозитория; для самого скрипта sudo не нужен:
bash scripts/install-python-libs-debian.sh
source .venv/bin/activate
```

По умолчанию окружение создаётся в `.venv` рядом с README. Другой путь: `bash scripts/install-python-libs-debian.sh --venv "$HOME/.venvs/nekrs-science"`. Ничего редактировать не нужно. Скрипт ставит готовые колёса без компиляции и после установки проверяет зависимости и работу библиотек. Для `Sinusoidal/build_sinusoidal_mesh.py` отдельно нужен исполняемый `gmsh` в PATH.

### Системные математические библиотеки (опционально)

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
