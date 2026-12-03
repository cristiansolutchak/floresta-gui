import 'host_platform.dart';

/// A browser has no Dart ABI, and the app there never spawns `florestad`.
HostPlatform currentHostPlatform() =>
    const HostPlatform(HostOs.other, CpuArch.other);
