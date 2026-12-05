#!/usr/bin/env python3
"""Build and update SabyrMap on an Android device, retaining its data."""

import argparse
from datetime import datetime, timezone
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import time

REPO = Path(__file__).resolve().parents[1]
APP = REPO / "app"
PACKAGE = "com.alpinequest.app"
CHUNK_BYTES = 24 * 1024 * 1024
CONFIG = Path.home() / ".config/sabyrmap/android-update.json"
ARTIFACTS = Path.home() / ".local/share/sabyrmap-test-artifacts/android-update"


class UpdateError(Exception):
    pass


def run(args, *, timeout=60, cwd=None, env=None):
    """Use argument arrays locally, including paths with spaces or Cyrillic."""
    try:
        result = subprocess.run(
            [str(arg) for arg in args],
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            errors="replace",
            timeout=timeout,
            cwd=cwd,
            env=env,
        )
    except subprocess.TimeoutExpired as error:
        raise UpdateError(f"Истекло время выполнения {args[0]}") from error
    if result.returncode:
        raise UpdateError((result.stdout + result.stderr)[-6000:].strip() or f"Ошибка {args[0]}")
    return result.stdout.strip()


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(CHUNK_BYTES), b""):
            digest.update(chunk)
    return digest.hexdigest()


def next_version(source, installed, installed_code):
    match = re.fullmatch(r"(\d+)\.(\d+)\.(\d+)\+(\d+)", source)
    previous = re.fullmatch(r"(\d+)\.(\d+)\.(\d+)", installed)
    if not match or not previous:
        raise UpdateError("Ожидается версия major.minor.patch+build в pubspec.yaml.")
    base = max(tuple(map(int, match.groups()[:3])), tuple(map(int, previous.groups())))
    name = f"{base[0]}.{base[1]}.{base[2] + 1}"
    return name, max(int(match[4]), installed_code) + 1


def installed_version(adb):
    value = adb("shell", "dumpsys", "package", PACKAGE)
    name = re.search(r"\bversionName=(\d+\.\d+\.\d+)\b", value)
    code = re.search(r"\bversionCode=(\d+)\b", value)
    if not name or not code:
        raise UpdateError(f"Устройство должно содержать установленный {PACKAGE}.")
    return name[1], int(code[1])


def choose_device(adb_path, requested):
    lines = run([adb_path, "devices", "-l"]).splitlines()[1:]
    ready = [line.split()[0] for line in lines if re.search(r"^\S+\s+device\b", line)]
    if requested:
        if requested not in ready:
            raise UpdateError(f"Устройство {requested} недоступно. Проверьте adb devices -l.")
        return requested
    if len(ready) != 1:
        raise UpdateError("Укажите --device SERIAL. Подключены: " + (", ".join(ready) or "нет устройств"))
    return ready[0]


def certificate(apksigner, apk):
    output = run([apksigner, "verify", "--print-certs", apk])
    digests = sorted(re.findall(r"^Signer #\d+ certificate SHA-256 digest: ([0-9a-f]+)$", output, re.MULTILINE))
    if not digests:
        raise UpdateError("Не удалось определить подпись APK.")
    return digests


def data_manifest(adb, workspace):
    folder = shlex.quote(workspace.rstrip("/") + "/landmarks")
    value = adb("shell", f"cd {folder} && find . -type f -exec sha256sum {{}} +", timeout=90)
    lines = value.splitlines()
    if any(not re.match(r"^[0-9a-f]{64}\s+", line) for line in lines):
        raise UpdateError("Не удалось прочитать контрольные суммы меток.")
    settings = adb("shell", "sha256sum " + shlex.quote(workspace.rstrip("/") + "/settings.json"))
    if not re.match(r"^[0-9a-f]{64}\s+", settings):
        raise UpdateError("Не удалось прочитать settings.json.")
    return {"landmarks": sorted(lines), "settings_sha256": settings.split()[0]}


def transfer_and_install(adb, apk, digest, log):
    remote_dir = adb("shell", "mktemp", "-d", "/data/local/tmp/sabyrmap-update.XXXXXX")
    if not re.fullmatch(r"/data/local/tmp/sabyrmap-update\.[A-Za-z0-9]+", remote_dir):
        raise UpdateError("Не удалось создать временный каталог установки.")
    try:
        remote_parts = []
        total = (apk.stat().st_size + CHUNK_BYTES - 1) // CHUNK_BYTES
        with tempfile.TemporaryDirectory(prefix="sabyrmap-upload-") as directory, apk.open("rb") as stream:
            for index in range(total):
                part = Path(directory) / f"part-{index:03d}"
                part.write_bytes(stream.read(CHUNK_BYTES))
                remote = remote_dir + "/" + part.name
                for attempt in range(4):
                    try:
                        adb("push", str(part), remote, timeout=60)
                        break
                    except UpdateError:
                        if attempt == 3:
                            raise
                        log(f"Повтор передачи части {index + 1}/{total}")
                        adb("wait-for-device", timeout=30)
                        time.sleep(1)
                remote_parts.append(remote)
                part.unlink()
            log(f"Передано {total} частей. Проверяю SHA-256.")
        remote_apk = remote_dir + "/app.apk"
        adb("shell", "cat " + shlex.join(remote_parts) + " > " + shlex.quote(remote_apk), timeout=90)
        if adb("shell", "sha256sum", remote_apk, timeout=90).split()[0] != digest:
            raise UpdateError("SHA-256 переданного APK не совпал. Установка остановлена.")
        result = adb("shell", "pm", "install", "-r", remote_apk, timeout=180)
        if "Success" not in result.splitlines():
            raise UpdateError("Android не подтвердил установку: " + result)
    finally:
        try:
            adb("shell", "rm", "-rf", remote_dir)
        except UpdateError:
            log(f"Не удалось убрать временный каталог {remote_dir}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--device", help="Serial из adb devices. По умолчанию из конфига либо единственное устройство.")
    parser.add_argument("--defines", type=Path, help="Локальный JSON с API_BASE_URL и MAP_SERVER_URL.")
    parser.add_argument("--config", type=Path, default=CONFIG, help="Локальный конфиг путей и устройства.")
    parser.add_argument("--dry-run", action="store_true", help="Проверить окружение и показать следующую версию без сборки.")
    args = parser.parse_args()
    config_path = args.config.expanduser()
    config = json.loads(config_path.read_text()) if config_path.is_file() else {}
    sdk = Path(config.get("android_sdk") or os.getenv("ANDROID_HOME") or os.getenv("ANDROID_SDK_ROOT")
               or Path.home() / "Android/Sdk").expanduser()
    adb_path = sdk / "platform-tools/adb"
    mise = shutil.which("mise")
    if not adb_path.is_file() or not mise:
        raise UpdateError("Нужны Android SDK и mise с Flutter/JDK 21.")
    build_tools = sorted(
        (path for path in (sdk / "build-tools").glob("*") if re.fullmatch(r"\d+\.\d+\.\d+", path.name)),
        key=lambda path: tuple(map(int, path.name.split("."))),
    )
    if not build_tools:
        raise UpdateError("Android SDK build-tools не установлены.")
    apksigner, aapt = build_tools[-1] / "apksigner", build_tools[-1] / "aapt"
    defines = args.defines or config.get("defines")
    if not defines:
        raise UpdateError(f"Задайте defines в {config_path} или --defines PATH.")
    defines = Path(defines).expanduser().resolve()
    values = json.loads(defines.read_text())
    for key in ("API_BASE_URL", "MAP_SERVER_URL"):
        if not isinstance(values.get(key), str) or not values[key].startswith(("http://", "https://")):
            raise UpdateError(f"В файле defines нужен адрес {key}.")
    keystore = Path(config.get("keystore") or Path.home() / ".android/debug.keystore").expanduser().resolve()
    if not keystore.is_file():
        raise UpdateError("Не найден прежний debug keystore.")
    serial = choose_device(adb_path, args.device or config.get("device"))

    def adb(*command, timeout=60):
        return run([adb_path, "-s", serial, *command], timeout=timeout)

    old_name, old_code = installed_version(adb)
    pubspec = APP / "pubspec.yaml"
    source = pubspec.read_text()
    version = re.search(r"^version: (\S+)\s*$", source, re.MULTILINE)
    if not version:
        raise UpdateError("Нет version в pubspec.yaml.")
    name, code = next_version(version[1], old_name, old_code)
    workspace = config.get("workspace_root") or f"/sdcard/Android/media/{PACKAGE}"
    build_command = [
        mise, "exec", "java@temurin-21", "--", "flutter", "build", "apk", "--debug",
        "--target-platform", "android-arm64", "--dart-define-from-file=" + str(defines),
    ]
    if args.dry_run:
        print(f"Устройство {serial}. Установлено {old_name}+{old_code}. Следующая версия {name}+{code}.")
        print("Сборка: " + shlex.join(build_command))
        print("Установка с сохранением данных, проверкой подписи и контрольных сумм.")
        return

    ARTIFACTS.mkdir(parents=True, exist_ok=True, mode=0o700)
    with (ARTIFACTS / "update.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as error:
            raise UpdateError("Другой запуск android_update.py уже работает.") from error
        stamp = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S-")
        output = Path(tempfile.mkdtemp(prefix=stamp, dir=ARTIFACTS))

        def log(message):
            print(message, flush=True)
            with (output / "update.log").open("a") as handle:
                handle.write(message + "\n")

        log(f"Устройство {serial}. Обновление {old_name}+{old_code} → {name}+{code}.")
        log(f"Журналы и резервная копия: {output}")
        result = {"device": serial, "version": name, "build": code, "status": "in_progress"}
        try:
            before = data_manifest(adb, workspace)
            (output / "data-before.json").write_text(json.dumps(before, ensure_ascii=False, indent=2))
            log(f"Сохраняю {len(before['landmarks'])} файлов меток и settings.json.")
            adb("pull", workspace.rstrip("/") + "/landmarks", str(output / "landmarks-before"), timeout=180)
            adb("pull", workspace.rstrip("/") + "/settings.json", str(output / "settings-before.json"))
            paths = adb("shell", "pm", "path", PACKAGE).splitlines()
            base = next((path.removeprefix("package:") for path in paths if path.endswith("/base.apk")), None)
            if not base:
                raise UpdateError("Не найден установленный base.apk.")
            adb("pull", base, str(output / "installed-before.apk"), timeout=180)
            old_certificate = certificate(apksigner, output / "installed-before.apk")
            (output / "installed-before.apk").unlink()
            # Recheck after the preflight in case another agent edited the version.
            if pubspec.read_text() != source:
                raise UpdateError("pubspec.yaml изменился во время подготовки. Повторите запуск.")
            replacement = source[:version.start(1)] + f"{name}+{code}" + source[version.end(1):]
            pubspec.write_text(replacement)
            env = dict(os.environ, LC_ALL="C.UTF-8", DEBUG_KEYSTORE=str(keystore))
            env.pop("SABYR_PREVIEW_BUILD", None)
            log("Собираю APK с JDK 21.")
            started = time.time()
            build = subprocess.run(
                build_command, cwd=APP, env=env, stdin=subprocess.DEVNULL,
                stdout=(output / "build.log").open("w"), stderr=subprocess.STDOUT,
            )
            if build.returncode:
                raise UpdateError(f"Сборка завершилась с ошибкой. Журнал {output / 'build.log'}")
            candidates = [
                APP / "build/app/outputs/flutter-apk/app-debug.apk",
                APP / "build/outputs/flutter-apk/app-debug.apk",
            ]
            apk = next((path for path in candidates if path.is_file() and path.stat().st_mtime >= started - 2), None)
            if apk is None:
                raise UpdateError("Сборка не создала свежий APK в ожидаемом каталоге.")
            badging = run([aapt, "dump", "badging", apk])
            package_info = re.search(r"package: name='([^']+)' versionCode='(\d+)' versionName='([^']+)'", badging)
            if not package_info or package_info.groups() != (PACKAGE, str(code), name):
                raise UpdateError("Пакет или версия собранного APK не совпали с ожидаемыми.")
            if certificate(apksigner, apk) != old_certificate:
                raise UpdateError("Подпись APK отличается от установленного приложения. Установка остановлена.")
            digest = sha256(apk)
            result["sha256"] = digest
            result["apk"] = str(apk)
            log("Сборка и подпись проверены. Передаю APK.")
            transfer_and_install(adb, apk, digest, log)
            if installed_version(adb) != (name, code):
                raise UpdateError("Установленная версия не совпала с новой.")
            installed_path = adb("shell", "pm", "path", PACKAGE).splitlines()[0].removeprefix("package:")
            if adb("shell", "sha256sum", installed_path, timeout=90).split()[0] != digest:
                raise UpdateError("SHA-256 установленного приложения не совпал.")
            launch = adb("shell", "am", "start", "-W", "-n", PACKAGE + "/.MainActivity")
            (output / "launch.log").write_text(launch + "\n")
            if "Status: ok" not in launch:
                raise UpdateError("Android не подтвердил запуск приложения.")
            after = data_manifest(adb, workspace)
            (output / "data-after.json").write_text(json.dumps(after, ensure_ascii=False, indent=2))
            if after != before:
                raise UpdateError("После обновления изменились метки или settings.json. Сверьте резервную копию и data-*.json.")
            result["status"] = "success"
            log(f"Готово. Установлена {name}+{code}, приложение запущено, метки и настройки проверены.")
        except (UpdateError, OSError, KeyboardInterrupt) as error:
            result["status"] = "failed"
            result["error"] = str(error) or "Прервано"
            raise
        finally:
            (output / "result.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")


if __name__ == "__main__":
    try:
        main()
    except (UpdateError, OSError, ValueError, StopIteration) as error:
        print(f"Ошибка: {error}", file=sys.stderr)
        sys.exit(1)
    except KeyboardInterrupt:
        print("Прервано. Проверьте последнюю запись result.json.", file=sys.stderr)
        sys.exit(130)
