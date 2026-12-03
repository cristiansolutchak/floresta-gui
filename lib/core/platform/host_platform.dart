import 'package:equatable/equatable.dart';

import 'host_platform_stub.dart' if (dart.library.ffi) 'host_platform_abi.dart';

enum HostOs {
  macos('macOS'),
  linux('Linux'),
  windows('Windows'),
  other('Unsupported OS');

  const HostOs(this.label);
  final String label;

  bool get isUnix => this == macos || this == linux;
}

enum CpuArch {
  arm64('arm64'),
  x64('x86_64'),
  other('unknown');

  const CpuArch(this.label);
  final String label;
}

/// How much upstream evidence exists that Floresta runs on a platform.
///
/// Source: `.github/workflows/rust.yml` cross-testing matrix
/// (ubuntu-latest, windows-latest, macos-latest).
enum UpstreamSupport {
  /// The upstream CI builds and tests on this OS/arch.
  ciTested,

  /// Plausible to build from source, but upstream CI does not cover it.
  untested,

  /// No known path to run florestad.
  unsupported,
}

class HostPlatform extends Equatable {
  const HostPlatform(this.os, this.arch);

  /// The platform this app runs on: from the Dart ABI on desktop
  /// (`host_platform_abi.dart`), unknown in a browser.
  factory HostPlatform.current() => currentHostPlatform();

  final HostOs os;
  final CpuArch arch;

  String get label => '${os.label} (${arch.label})';

  /// For the app's server to tell the web build what it runs on.
  Map<String, Object?> toJson() => {'os': os.name, 'arch': arch.name};

  /// Unknown names read as [HostOs.other] / [CpuArch.other].
  factory HostPlatform.fromJson(Map<String, Object?> json) => HostPlatform(
    HostOs.values.asNameMap()[json['os']] ?? HostOs.other,
    CpuArch.values.asNameMap()[json['arch']] ?? CpuArch.other,
  );

  /// GitHub-hosted `macos-latest` runners are arm64 and `ubuntu-latest` /
  /// `windows-latest` are x64, so only those pairs count as CI-tested.
  UpstreamSupport get upstreamSupport => switch ((os, arch)) {
    (HostOs.macos, CpuArch.arm64) => UpstreamSupport.ciTested,
    (HostOs.linux, CpuArch.x64) => UpstreamSupport.ciTested,
    (HostOs.windows, CpuArch.x64) => UpstreamSupport.ciTested,
    (HostOs.other, _) || (_, CpuArch.other) => UpstreamSupport.unsupported,
    _ => UpstreamSupport.untested,
  };

  /// Executable file name of the daemon on this OS.
  String get florestadFileName =>
      os == HostOs.windows ? 'florestad.exe' : 'florestad';

  String get pathSeparator => os == HostOs.windows ? r'\' : '/';
  String get pathListSeparator => os == HostOs.windows ? ';' : ':';

  @override
  List<Object?> get props => [os, arch];
}

/// What Diagnostics says the app runs on. In the web build that is the
/// machine of the app's server, not the browser's: "Umbrel · Linux
/// (arm64)" when the server was told the name of its host
/// (`FLORESTA_HOST_LABEL`), "Linux (x86_64) server" otherwise.
String describeHost(
  HostPlatform platform, {
  bool viaServer = false,
  String? host,
}) {
  final name = host?.trim();
  if (name != null && name.isNotEmpty) return '$name · ${platform.label}';
  return viaServer ? '${platform.label} server' : platform.label;
}
