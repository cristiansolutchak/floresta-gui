import 'dart:convert';

import 'package:floresta_gui/app/web_overrides.dart';
import 'package:floresta_gui/core/platform/host_platform.dart';
import 'package:floresta_gui/core/remote/server_api.dart';
import 'package:floresta_gui/core/remote/server_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const linuxArm = HostPlatform(HostOs.linux, CpuArch.arm64);

  test('a platform survives the trip from the server', () {
    expect(HostPlatform.fromJson(linuxArm.toJson()), linuxArm);
    expect(
      HostPlatform.fromJson(const {'os': 'beos', 'arch': 'm68k'}),
      const HostPlatform(HostOs.other, CpuArch.other),
    );
  });

  test('describes the desktop, a server and a named host', () {
    expect(describeHost(linuxArm), 'Linux (arm64)');
    expect(describeHost(linuxArm, viaServer: true), 'Linux (arm64) server');
    expect(
      describeHost(linuxArm, viaServer: true, host: 'Umbrel'),
      'Umbrel · Linux (arm64)',
    );
    expect(
      describeHost(linuxArm, viaServer: true, host: ' '),
      'Linux (arm64) server',
    );
  });

  AppServerClient serving(http.Response Function(http.Request) answer) =>
      AppServerClient(
        Uri.parse('http://umbrel.local:3000'),
        client: MockClient((r) async => answer(r)),
      );

  test(
    'the web build shows the server\'s platform, not "Unsupported OS"',
    () async {
      final server = serving((r) {
        expect(r.url.path, ServerApi.host);
        return http.Response(
          jsonEncode({'platform': linuxArm.toJson(), 'host': 'Umbrel'}),
          200,
        );
      });
      expect(await serverHostDescription(server), 'Umbrel · Linux (arm64)');
    },
  );

  test('an older or unreachable server still opens the app', () async {
    expect(
      await serverHostDescription(
        serving((_) => http.Response('{"error":"not found"}', 404)),
      ),
      unknownServerHost,
    );
    expect(
      await serverHostDescription(
        serving((_) => throw http.ClientException('down')),
      ),
      unknownServerHost,
    );
  });
}
