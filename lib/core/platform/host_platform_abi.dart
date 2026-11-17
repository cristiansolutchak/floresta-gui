import 'dart:ffi' show Abi;

import 'host_platform.dart';

/// Derives the platform from the running Dart ABI.
///
/// `Abi.current()` reports the architecture the app was compiled for, which
/// on Apple Silicon under Rosetta is x64. That is the right answer here: it
/// is the architecture a `florestad` binary must match to be spawned
/// without translation surprises.
HostPlatform hostPlatformFromAbi(Abi abi) => switch (abi) {
  Abi.macosArm64 => const HostPlatform(HostOs.macos, CpuArch.arm64),
  Abi.macosX64 => const HostPlatform(HostOs.macos, CpuArch.x64),
  Abi.linuxArm64 => const HostPlatform(HostOs.linux, CpuArch.arm64),
  Abi.linuxX64 => const HostPlatform(HostOs.linux, CpuArch.x64),
  Abi.windowsArm64 => const HostPlatform(HostOs.windows, CpuArch.arm64),
  Abi.windowsX64 => const HostPlatform(HostOs.windows, CpuArch.x64),
  _ => const HostPlatform(HostOs.other, CpuArch.other),
};

HostPlatform currentHostPlatform() => hostPlatformFromAbi(Abi.current());
