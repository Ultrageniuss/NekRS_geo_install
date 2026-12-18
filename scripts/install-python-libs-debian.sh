#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' 'Usage: install-python-libs-debian.sh [--venv PATH]' \
    'Creates .venv in the repository by default. No sudo or changes to system Python.'
}
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
venv="$root/.venv"
case "${1:-}" in
  "") ;;
  -h|--help) usage; exit 0 ;;
  --venv)
    if [[ $# != 2 || -z "$2" ]]; then usage >&2; exit 2; fi
    venv="$2" ;;
  *) usage >&2; exit 2 ;;
esac
[[ "$venv" == /* ]] || venv="$PWD/$venv"
if ! command -v python3 >/dev/null; then
  echo 'Install Python first: sudo apt install python3 python3-venv' >&2
  exit 1
fi
python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else "Python 3.11 or newer is required")'
if [[ ! -e "$venv" ]]; then
  if ! python3 -m venv "$venv"; then
    echo 'On Debian install python3-venv, then retry with a new --venv path.' >&2
    exit 1
  fi
elif [[ ! -f "$venv/pyvenv.cfg" || ! -x "$venv/bin/python" ]]; then
  printf 'Not a Python virtual environment: %s\n' "$venv" >&2
  exit 1
fi

py="$venv/bin/python"
"$py" -I - "$venv" <<'PY'
from pathlib import Path
import sys
if (sys.prefix == sys.base_prefix or Path(sys.prefix).resolve() != Path(sys.argv[1]).resolve()
        or sys.version_info < (3, 11)):
    raise SystemExit("Expected an isolated virtual environment with Python 3.11+")
if any(line.strip().lower().replace(" ", "") == "include-system-site-packages=true"
       for line in (Path(sys.prefix) / "pyvenv.cfg").read_text().splitlines()):
    raise SystemExit("Use a virtual environment without --system-site-packages")
PY
"$py" -I -m pip --isolated install --only-binary=:all: -r "$root/requirements-science.txt"
"$py" -I -m pip --isolated check
"$py" -I - <<'PY'
import h5py
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import meshio
import numpy as np
import pandas as pd
import scipy
from scipy import linalg
import sympy

assert np.allclose(linalg.solve([[2., 0.], [0., 4.]], [4., 8.]), [2., 2.])
assert sympy.diff(sympy.Symbol("x")**2, sympy.Symbol("x")) == 2*sympy.Symbol("x")
assert pd.Series([1, 2, 3]).sum() == 6
with h5py.File("smoke.h5", "w", driver="core", backing_store=False) as f:
    f["values"] = [1, 2]
    assert f["values"][:].tolist() == [1, 2]
mesh = meshio.Mesh(np.array([[0., 0., 0.], [1., 0., 0.], [0., 1., 0.]]), [("triangle", [[0, 1, 2]])])
assert len(mesh.cells[0].data) == 1
plt.plot([0, 1], [0, 1])
plt.gcf().canvas.draw()
plt.close()
for mod in (np, scipy, sympy, pd, matplotlib, h5py, meshio):
    print(f"{mod.__name__} {mod.__version__}")
PY
printf 'To activate: source %q\n' "$venv/bin/activate"
