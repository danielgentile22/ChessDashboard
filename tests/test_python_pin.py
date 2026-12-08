"""
tests/test_python_pin.py
========================
``.python-version`` is the one Python pin. The Makefile (``uv sync``) and CI
(``python-version-file``) read the file itself; the places that must restate the
version (the Docker base image, the tool targets in ``pyproject.toml``) are held
to it here, so a bump that misses one of them fails the suite. The same goes for
the uv version, restated in the Dockerfile and CI.
"""
from __future__ import annotations

import re
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PIN = (ROOT / ".python-version").read_text().strip()
CI = (ROOT / ".github" / "workflows" / "ci.yml").read_text()
DOCKERFILE = (ROOT / "Dockerfile").read_text()


def test_pin_is_a_minor_version():
    assert re.fullmatch(r"3\.\d+", PIN), f".python-version should be X.Y, got {PIN!r}"


def test_docker_base_image_matches_the_pin():
    bases = re.findall(r"^FROM python:(\d+\.\d+)[-\s]", DOCKERFILE, re.M)
    assert bases == [PIN], f"Dockerfile base image Python {bases} != .python-version {PIN}"


def test_ci_reads_the_pin_file():
    assert "python-version-file: .python-version" in CI
    assert not re.search(r"^\s*python-version:", CI, re.M), "CI restates the Python version"


def test_pyproject_targets_match_the_pin():
    pyproject = tomllib.loads((ROOT / "pyproject.toml").read_text())
    assert pyproject["project"]["requires-python"] == f">={PIN}"
    assert pyproject["tool"]["mypy"]["python_version"] == PIN
    assert pyproject["tool"]["ruff"]["target-version"] == "py" + PIN.replace(".", "")


def test_uv_version_matches_between_docker_and_ci():
    docker_uv = re.findall(r"ghcr\.io/astral-sh/uv:([\d.]+)", DOCKERFILE)
    ci_uv = re.findall(r'^\s*version: "([\d.]+)"', CI, re.M)
    assert len(docker_uv) == 1 and ci_uv == docker_uv, (
        f"uv version differs: Dockerfile {docker_uv}, CI {ci_uv}")
