#!/usr/bin/env python3
"""Check the Flutter engine, compiled app and native assets in a release APK."""

import argparse
import json
import struct
from zipfile import ZipFile


ANDROID_TARGETS = {
    "android-arm": ("armeabi-v7a", "android_arm", 1, 40),
    "android-arm64": ("arm64-v8a", "android_arm64", 2, 183),
    "android-x64": ("x86_64", "android_x64", 2, 62),
}


def validate_library(apk, path, elf_class, machine):
    try:
        library = apk.getinfo(path)
    except KeyError:
        return f"{path} is missing"

    header_size = 52 if elf_class == 1 else 64
    with apk.open(library) as stream:
        header = stream.read(header_size)
    if (
        len(header) != header_size
        or header[:6] != b"\x7fELF" + bytes((elf_class, 1))
        or struct.unpack_from("<HH", header, 16) != (3, machine)
    ):
        return f"{path} is not a valid Android shared library"

    if elf_class == 1:
        program_offset = struct.unpack_from("<I", header, 28)[0]
        program_size, program_count = struct.unpack_from("<HH", header, 42)
        expected_size = 32
    else:
        program_offset = struct.unpack_from("<Q", header, 32)[0]
        program_size, program_count = struct.unpack_from("<HH", header, 54)
        expected_size = 56
    if (
        program_offset < header_size
        or program_size != expected_size
        or program_count == 0
        or program_offset + program_size * program_count > library.file_size
    ):
        return f"{path} has an invalid ELF program header table"
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk")
    parser.add_argument("targets", help="Comma-separated Flutter Android targets")
    args = parser.parse_args()
    targets = args.targets.split(",")
    unknown = set(targets) - ANDROID_TARGETS.keys()
    if unknown:
        parser.error("Unsupported Android targets: " + ", ".join(sorted(unknown)))

    with ZipFile(args.apk) as apk:
        manifest_path = "assets/flutter_assets/NativeAssetsManifest.json"
        try:
            manifest = json.loads(apk.read(manifest_path))["native-assets"]
        except (KeyError, ValueError) as error:
            parser.exit(1, f"Invalid Flutter native assets manifest: {error}\n")

        failures = []
        for target in targets:
            abi, manifest_target, elf_class, machine = ANDROID_TARGETS[target]
            libraries = {"libapp.so", "libflutter.so"}
            native_assets = manifest.get(manifest_target)
            if not native_assets:
                failures.append(f"{manifest_path} has no native assets for {target}")
                continue
            libraries.update(
                asset[1]
                for asset in native_assets.values()
                if len(asset) == 2 and asset[0] == "absolute"
            )
            for name in sorted(libraries):
                error = validate_library(apk, f"lib/{abi}/{name}", elf_class, machine)
                if error:
                    failures.append(error)
    if failures:
        parser.exit(1, "\n".join(failures) + "\n")
    print("Verified Flutter startup libraries for " + ", ".join(targets))


if __name__ == "__main__":
    main()
