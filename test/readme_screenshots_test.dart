// Renders the README screenshots from the real app, with made-up data.
//
// Skipped in the normal suite. On macOS (it uses Menlo for monospace text):
//
//   flutter test test/readme_screenshots_test.dart \
//     --dart-define=README_SCREENSHOTS=true
//
// Writes the screens (PNG) and the cover (JPEG) at 2x into
// .github/screenshots/. Nothing comes from a real node or wallet: the
// peers use documentation addresses (RFC 5737) and the wallet is the
// Bitcoin Core regtest fixture. The cover needs the logo art
// (assets/app-icon/img-announcement-post1.png), which is not in git.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:floresta_gui/app/app.dart';
import 'package:floresta_gui/core/build_flavor.dart';
import 'package:floresta_gui/core/logging/log_buffer.dart';
import 'package:floresta_gui/core/platform/host_platform.dart';
import 'package:floresta_gui/core/providers.dart';
import 'package:floresta_gui/core/storage/shared_preferences_store.dart';
import 'package:floresta_gui/features/installation/domain/floresta_version.dart';
import 'package:floresta_gui/features/installation/domain/installation.dart';
import 'package:floresta_gui/features/installation/presentation/installation_providers.dart';
import 'package:floresta_gui/features/node/data/rpc_models.dart';
import 'package:floresta_gui/features/node/data/utreexo_peer_finder.dart';
import 'package:floresta_gui/features/node/domain/node_process_state.dart';
import 'package:floresta_gui/features/node/domain/peer.dart';
import 'package:floresta_gui/features/node/domain/swift_sync.dart';
import 'package:floresta_gui/features/node/domain/utreexo_peer.dart';
import 'package:floresta_gui/features/node/presentation/node_controller.dart';
import 'package:floresta_gui/features/node/presentation/utreexo_peer_controller.dart';
import 'package:floresta_gui/features/wallet/data/bip32_address_deriver.dart';
import 'package:floresta_gui/features/wallet/data/wallet_sync_engine.dart';
import 'package:floresta_gui/features/wallet/presentation/wallet_controller.dart';
import 'package:floresta_gui/features/wallet/presentation/wallet_sync_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' hide State;
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fakes.dart';
import 'helpers/wallet_fixtures.dart';

const _enabled = bool.fromEnvironment('README_SCREENSHOTS');
const _out = '.github/screenshots';
const _size = Size(1280, 800);
const _ratio = 2.0;
final _shot = GlobalKey();

const _height = 948316;

const _installed = FlorestaInstallation(
  executablePath: '/Users/satoshi/.floresta-gui/bin/florestad',
  source: ExecutableSource.managed,
  version: FlorestaVersion(0, 10, 0),
);

/// florestad v0.10.0's `getblockchaininfo` (Core's shape), for a node at
/// the tip.
Map<String, Object?> _chainInfo(
  DateTime now, {
  String chain = 'main',
  int height = _height,
}) => {
  'chain': chain,
  'blocks': height,
  'headers': height,
  'bestblockhash':
      '00000000000000000001b3f7c2e9a64d1f0c8e5a7b2d4c6e8f0a1b3c5d7e9f20',
  'bits': '17023a04',
  'target': '00000000000000000002${'3a04' * 11}',
  'difficulty': 1.2e14,
  'time':
      now.subtract(const Duration(minutes: 4)).millisecondsSinceEpoch ~/ 1000,
  'mediantime':
      now.subtract(const Duration(minutes: 55)).millisecondsSinceEpoch ~/ 1000,
  'verificationprogress': 1.0,
  'initialblockdownload': false,
  'chainwork':
      '0000000000000000000000000000000000000000c1d2e3f4a5b6c7d8e9f0a1b2',
  'size_on_disk': 1610612736,
  'pruned': true,
  'pruneheight': height + 1,
  'automatic_pruning': true,
  'prune_target_size': 0,
  'warnings': <String>[],
};

Peer _peer(
  int id,
  String address,
  String agent, {
  bool inbound = false,
  String transport = 'V2',
  List<String> services = const ['NETWORK', 'WITNESS', 'P2P_V2'],
  String kind = 'outbound-full-relay',
}) => Peer(
  id: id,
  address: address,
  userAgent: agent,
  inbound: inbound,
  kind: kind,
  state: 'Ready',
  transport: transport,
  initialHeight: _height - id,
  services: services,
);

const _utreexo = ['NETWORK', 'WITNESS', 'UTREEXO', 'UTREEXO_ARCHIVE'];

final _peers = [
  // The app adds Utreexo archive peers itself (addnode), so these are
  // manual.
  _peer(
    1,
    '192.0.2.18:8333',
    '/Floresta:0.10.0/',
    services: _utreexo,
    kind: 'manual',
  ),
  _peer(
    2,
    '198.51.100.7:8333',
    '/utreexod:0.5.0/',
    services: _utreexo,
    kind: 'manual',
  ),
  _peer(3, '203.0.113.42:8333', '/Satoshi:30.0.0/'),
  _peer(4, '192.0.2.77:8333', '/Satoshi:29.1.0/'),
  _peer(5, '198.51.100.120:8333', '/Satoshi:30.0.0/', transport: 'V1'),
  _peer(6, '203.0.113.9:8333', '/Satoshi:28.2.0/', kind: 'block-relay-only'),
  _peer(7, '192.0.2.201:8333', '/Satoshi:30.0.0/'),
  _peer(
    8,
    '198.51.100.33:8333',
    '/Satoshi:29.0.0/',
    kind: 'feeler',
    transport: 'V1',
  ),
];

/// florestad v0.10.0 lines (short targets), as the log tests use them.
List<LogLine> _logs(DateTime now) {
  var t = DateTime(now.year, now.month, now.day, 14, 2, 8);
  String two(int n) => n.toString().padLeft(2, '0');
  final lines = [
    ('node', 'Loading blockchain database'),
    ('node', 'RPC cookie file written to /Users/satoshi/.floresta/.cookie'),
    ('node', 'RPC server is running at 127.0.0.1:8332'),
    ('node', 'Electrum Server is running at 127.0.0.1:50001'),
    ('node', 'Loading watch-only wallet'),
    ('watch_only', 'loaded 2 descriptors'),
    ('wire', 'Connected to peer 192.0.2.18:8333'),
    ('wire', 'Connected to peer 198.51.100.7:8333'),
    ('wire', 'Connected to peer 203.0.113.42:8333'),
    ('chain', 'New tip! height=${_height - 2}'),
    ('electrum', 'client connected'),
    ('chain', 'New tip! height=${_height - 1}'),
    ('wire', 'Connected to peer 192.0.2.77:8333'),
    ('chain', 'New tip! height=$_height'),
  ];
  return [
    for (final (target, message) in lines)
      LogLine(
        t = t.add(const Duration(seconds: 37)),
        LogSource.stdout,
        '${t.year}-${two(t.month)}-${two(t.day)} '
        '${two(t.hour)}:${two(t.minute)}:${two(t.second)}  '
        'INFO $target: $message',
      ),
  ];
}

Future<void> _loadFonts() async {
  final grotesk = FontLoader('SpaceGrotesk');
  for (final w in ['Light', 'Regular', 'Medium', 'SemiBold', 'Bold']) {
    grotesk.addFont(
      rootBundle.load('assets/fonts/Space_Grotesk/static/SpaceGrotesk-$w.ttf'),
    );
  }
  await grotesk.load();

  // <flutter>/bin/cache/artifacts/engine/<host>/flutter_tester
  final artifacts = File(Platform.resolvedExecutable).parent.parent.parent;
  final icons = File(
    '${artifacts.path}/material_fonts/MaterialIcons-Regular.otf',
  );
  await (FontLoader(
    'MaterialIcons',
  )..addFont(icons.readAsBytes().then(ByteData.sublistView))).load();

  final mono = File('/System/Library/Fonts/Menlo.ttc');
  await (FontLoader(
    'Menlo',
  )..addFont(mono.readAsBytes().then(ByteData.sublistView))).load();
}

class _Scene {
  final install = FakeInstallationRepository(const Right(_installed));
  final rpc = FakeNodeRpcRepository();
  final manager = FakeProcessManager();
  final wallet = FakeWalletRepository();

  Future<void> pump(
    WidgetTester tester, {
    required Brightness brightness,
    String network = 'bitcoin',
    bool onboarded = true,
    Map<String, Object> prefs = const {},
  }) async {
    tester.view.physicalSize = _size * _ratio;
    tester.view.devicePixelRatio = _ratio;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    SharedPreferences.setMockInitialValues({
      'settings.onboardingComplete': onboarded,
      'settings.network': network,
      'ui.sidebarCompact': false,
      ...prefs,
    });
    final store = SharedPreferencesStore(await SharedPreferences.getInstance());
    await tester.pumpWidget(
      RepaintBoundary(
        key: _shot,
        child: ProviderScope(
          retry: (_, _) => null,
          overrides: [
            preferencesStoreProvider.overrideWithValue(store),
            hostPlatformProvider.overrideWithValue(
              const HostPlatform(HostOs.macos, CpuArch.arm64),
            ),
            environmentProvider.overrideWithValue(const {
              'HOME': '/Users/satoshi',
            }),
            installationRepositoryProvider.overrideWithValue(install),
            nodeRpcRepositoryProvider.overrideWithValue(rpc),
            nodeProcessManagerProvider.overrideWithValue(manager),
            walletRepositoryProvider.overrideWithValue(wallet),
            preflightProbeProvider.overrideWithValue(FakePreflightProbe()),
            swiftSyncHintsProvider.overrideWithValue(FakeSwiftSyncHints()),
            electrumProbeProvider.overrideWithValue(FakeElectrumProbe()),
            buildFlavorProvider.overrideWithValue(BuildFlavor.production),
            walletEngineFactoryProvider.overrideWithValue((account) {
              final server = FixtureElectrumClient();
              final engine = WalletSyncEngine(
                account: account,
                client: server,
                chain: FixtureChainView(),
                store: MemoryWalletStore(),
                deriver: Bip32AddressDeriver(),
                coverage: 25,
                indexingGrace: Duration.zero,
              );
              server.indexFixtureChain(
                engine.scripts.map((s) => s.scriptPubKey),
              );
              return engine;
            }),
            peerProbeProvider.overrideWithValue(
              (_, _, _) async => const PeerProbe.failed('screenshots'),
            ),
            utreexoPeerFinderProvider.overrideWithValue(
              UtreexoPeerFinder(
                rpc: rpc,
                resolve: (_) async => const [],
                probe: (_, _, _) async => const PeerProbe.failed('screenshots'),
              ),
            ),
          ],
          child: const FlorestaApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }
}

Future<void> _save(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  final boundary =
      _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: _ratio);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_out/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Future<void> _open(WidgetTester tester, String item) async {
  await tester.tap(find.text(item).first);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    if (_enabled) await _loadFonts();
  });

  for (final brightness in Brightness.values) {
    final suffix = brightness == Brightness.dark ? 'dark' : 'light';

    testWidgets('node screens ($suffix)', skip: !_enabled, (tester) async {
      final now = DateTime.now();
      final scene = _Scene()
        ..rpc.info = Right(RpcModels.blockchainInfo(_chainInfo(now)))
        ..rpc.peers = _peers
        ..manager.logs = _logs(now)
        // Started by this app (it adopts the running process).
        ..manager.adoptable = ProcessRunning(
          4242,
          now.subtract(const Duration(hours: 3)),
        );
      await scene.pump(tester, brightness: brightness);
      await _save(tester, 'overview-$suffix');
      for (final item in ['Peers', 'Logs']) {
        await _open(tester, item);
        await _save(tester, '${item.toLowerCase()}-$suffix');
      }
    });

    testWidgets('swift sync ($suffix)', skip: !_enabled, (tester) async {
      final now = DateTime.now();
      final scene = _Scene()
        ..rpc.info = Right(
          RpcModels.blockchainInfo({
            ..._chainInfo(now),
            'blocks': 0,
            'initialblockdownload': true,
            'verificationprogress': 0.0,
          }),
        )
        ..rpc.peers = _peers
        ..manager.logs = _logs(now)
        ..manager.adoptable = ProcessRunning(
          4242,
          now.subtract(const Duration(hours: 2)),
        )
        ..manager.swiftSync = const SwiftSyncProgress(
          phase: SwiftSyncPhase.running,
          processed: 612480,
          stopHeight: 940000,
          workers: 10,
        );
      await scene.pump(
        tester,
        brightness: brightness,
        prefs: const {'settings.swiftSync': true},
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(FlorestaApp)),
      );
      await container.read(nodeControllerProvider.notifier).refresh();
      await _open(tester, 'Sync');
      await _save(tester, 'sync-$suffix');
    });

    testWidgets('wallet ($suffix)', skip: !_enabled, (tester) async {
      final scene = _Scene()
        ..rpc.info = Right(
          RpcModels.blockchainInfo(
            _chainInfo(DateTime.now(), chain: 'regtest', height: 104),
          ),
        )
        ..wallet.descriptors = Right([
          vectorType('wpkh')['external']! as String,
          vectorType('wpkh')['internal']! as String,
        ]);
      await scene.pump(tester, brightness: brightness, network: 'regtest');
      await _open(tester, 'Wallet');
      await _save(tester, 'wallet-$suffix');
    });

    testWidgets('welcome ($suffix)', skip: !_enabled, (tester) async {
      await _Scene().pump(tester, brightness: brightness, onboarded: false);
      await _save(tester, 'welcome-$suffix');
    });
  }

  // After the screens: it shows two of them. The 3D logo art is kept out
  // of git, so without it there is no cover to make.
  const art = 'assets/app-icon/img-announcement-post1.png';
  testWidgets('cover', skip: !_enabled || !File(art).existsSync(), (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 640) * _ratio;
    tester.view.devicePixelRatio = _ratio;
    addTearDown(tester.view.reset);
    final images = await tester.runAsync(() async {
      Future<ui.Image> decode(String path) async {
        final codec = await ui.instantiateImageCodec(
          File(path).readAsBytesSync(),
        );
        return (await codec.getNextFrame()).image;
      }

      return [
        await decode(art),
        await decode('$_out/sync-light.png'),
        await decode('$_out/overview-dark.png'),
      ];
    });
    await tester.pumpWidget(
      RepaintBoundary(
        key: _shot,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: _Cover(art: images![0], back: images[1], front: images[2]),
        ),
      ),
    );
    await _save(tester, 'cover');
    // The logo art is a photo: as JPEG it is a quarter of the PNG's size.
    final jpeg = Process.runSync('sips', [
      '-s', 'format', 'jpeg', '-s', 'formatOptions', '85', //
      '$_out/cover.png', '--out', '$_out/cover.jpg',
    ]);
    expect(jpeg.exitCode, 0, reason: '${jpeg.stderr}');
    File('$_out/cover.png').deleteSync();
  });
}

/// The README's cover, after the beta launch post's art: the 3D logo on
/// green, the pitch on the left, two screens in perspective on the right
/// (one light, one dark, as the app follows the system's appearance).
class _Cover extends StatelessWidget {
  const _Cover({required this.art, required this.back, required this.front});

  final ui.Image art;
  final ui.Image back;
  final ui.Image front;

  static const _ink = Color(0xFFEEF6F4);

  @override
  Widget build(BuildContext context) {
    Widget shot(ui.Image image, {double dim = 1}) => Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 1 / 1800)
        ..rotateX(4 * 3.14159 / 180)
        ..rotateY(14 * 3.14159 / 180),
      child: Container(
        width: 660,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0x1FFFFFFF)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x73000000),
              blurRadius: 80,
              offset: Offset(0, 30),
            ),
            BoxShadow(
              color: Color(0x4D000000),
              blurRadius: 24,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: ColorFiltered(
            colorFilter: ColorFilter.matrix([
              dim, 0, 0, 0, 0, //
              0, dim, 0, 0, 0, //
              0, 0, dim, 0, 0, //
              0, 0, 0, 1, 0, //
            ]),
            child: AspectRatio(
              aspectRatio: image.width / image.height,
              child: RawImage(image: image, fit: BoxFit.cover),
            ),
          ),
        ),
      ),
    );

    Widget glow(Color color, {required double size}) => SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
            stops: const [0, .7],
          ),
        ),
      ),
    );

    return DefaultTextStyle(
      style: const TextStyle(fontFamily: 'SpaceGrotesk', color: _ink),
      child: SizedBox(
        width: 1280,
        height: 640,
        child: ClipRect(
          child: Stack(
            children: [
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF1D3A37),
                        Color(0xFF2A4F4B),
                        Color(0xFF16302D),
                      ],
                      stops: [0, .45, 1],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 1000 - 560,
                top: 190 - 560,
                child: glow(const Color(0xFF3F6D68), size: 1120),
              ),
              Positioned(
                left: 128 - 480,
                top: 576 - 480,
                child: glow(const Color(0xFF0F2624), size: 960),
              ),
              // The logo floats between the pitch and the screens.
              Positioned(
                left: 162,
                top: -60,
                width: 736,
                height: 414,
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (rect) => const RadialGradient(
                    colors: [Colors.white, Colors.white, Colors.transparent],
                    stops: [0, .6, 1],
                  ).createShader(rect),
                  child: Opacity(
                    opacity: .9,
                    child: RawImage(image: art, fit: BoxFit.cover),
                  ),
                ),
              ),
              Positioned(
                right: -160,
                top: -260,
                child: glow(const Color(0x33DCFFF8), size: 760),
              ),
              Positioned(left: 656, top: 58, child: shot(back, dim: .94)),
              Positioned(left: 560, top: 294, child: shot(front)),
              Positioned(
                left: 56,
                top: 46,
                child: Row(
                  children: [
                    const CustomPaint(
                      size: Size(26, 26 * 25 / 27),
                      painter: _LogoPainter(),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'Floresta',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -.24,
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 56,
                bottom: 54,
                width: 500,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x24F7931A),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0x73F7931A)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: Color(0xFFF7931A),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0xFFF7931A),
                                  blurRadius: 10,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 9),
                          const Text(
                            'Open source · Utreexo full node',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              letterSpacing: .45,
                              color: Color(0xFFFFB04A),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text.rich(
                      TextSpan(
                        text: 'Your own\nBitcoin node.\n',
                        children: [
                          TextSpan(
                            text: 'No terminal.',
                            style: TextStyle(color: Color(0xFF9FE3D3)),
                          ),
                        ],
                      ),
                      style: TextStyle(
                        fontSize: 56,
                        height: 1.02,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -1.74,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Install, sync and monitor a Floresta node, a '
                      'lightweight Utreexo full node, from your desktop or '
                      'your Umbrel.',
                      style: TextStyle(
                        fontSize: 19,
                        height: 1.42,
                        color: Color(0xFFBFD6D1),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final tag in [
                          'Swift Sync',
                          'Electrum server',
                          'Watch-only wallet',
                          'macOS · Linux · Windows',
                          'Umbrel',
                        ])
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0x12FFFFFF),
                              borderRadius: BorderRadius.circular(7),
                              border: Border.all(
                                color: const Color(0x24FFFFFF),
                              ),
                            ),
                            child: Text(
                              tag,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFFDCEEE9),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// assets/icon.svg, which is only rectangles ("M x y H x2 V y2 ... Z"):
/// drawn directly, as flutter_svg parses off the test's fake clock.
class _LogoPainter extends CustomPainter {
  const _LogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final svg = File('assets/icon.svg').readAsStringSync();
    final k = size.width / 27;
    final paint = Paint()..color = Colors.white;
    for (final m in RegExp(
      r'd="M([\d.]+) ([\d.]+)H([\d.]+)V([\d.]+)',
    ).allMatches(svg)) {
      final v = [for (var i = 1; i <= 4; i++) double.parse(m.group(i)!)];
      canvas.drawRect(
        Rect.fromLTRB(v[0] * k, v[1] * k, v[2] * k, v[3] * k),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_LogoPainter oldDelegate) => false;
}
