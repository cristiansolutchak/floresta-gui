import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/providers.dart';
import '../../../shared/widgets/common.dart';
import '../../installation/presentation/installation_providers.dart';
import '../../node/domain/node_status.dart';
import '../../node/presentation/node_controller.dart';
import '../../wallet/presentation/wallet_rescan_controller.dart';
import '../data/app_reset_service.dart';
import '../domain/app_reset.dart';
import 'settings_controller.dart';

final appResetServiceProvider = Provider<AppResetService>(
  (ref) => AppResetService(
    prefs: ref.watch(preferencesStoreProvider),
    paths: ref.watch(appPathsProvider),
  ),
);

/// Three separate resets, plus what uninstalling the app leaves.
/// Every action needs the node stopped and an explicit confirmation.
/// While one runs, all are disabled and the running one says so: deleting
/// a mainnet chain state can take a while.
class ResetPanel extends ConsumerStatefulWidget {
  const ResetPanel({super.key});

  @override
  ConsumerState<ResetPanel> createState() => _ResetPanelState();
}

class _ResetPanelState extends ConsumerState<ResetPanel> {
  /// The reset in progress, if any.
  ResetScope? _busy;

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(appResetServiceProvider);
    final settings = ref.watch(settingsControllerProvider);
    final platform = ref.watch(hostPlatformProvider);
    final env = ref.watch(environmentProvider);
    final paths = ref.watch(appPathsProvider);
    final status = ref.watch(nodeControllerProvider);
    final nodeUp =
        status.process.isActive || status.api == ApiReachability.reachable;
    final dataDir = settings.effectiveDataDir(
      homeDir: env['HOME'] ?? env['USERPROFILE'],
      separator: platform.pathSeparator,
    );
    final managed = service.managedFloresta.isNotEmpty;

    Future<void> run(Future<void> Function() action) async {
      if (nodeUp) {
        showMessage(context, 'Stop the node first, then try again.');
        return;
      }
      await action();
    }

    Widget row({
      required String title,
      required String body,
      required String button,
      required String busyLabel,
      required ResetScope scope,
      required VoidCallback? onPressed,
      bool danger = false,
    }) {
      final text = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: context.text.titleSmall),
          const SizedBox(height: 2),
          Text(body, style: context.text.bodySmall),
        ],
      );
      final action = OutlinedButton(
        style: danger
            ? OutlinedButton.styleFrom(foregroundColor: context.colors.danger)
            : null,
        onPressed: _busy == null ? onPressed : null,
        child: _busy == scope
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox.square(
                    dimension: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  Text(busyLabel),
                ],
              )
            : Text(button),
      );
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        // The button goes under the text on a phone, where side by side
        // would leave the text only a few words wide.
        child: LayoutBuilder(
          builder: (context, box) => box.maxWidth < 420
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [text, const SizedBox(height: 8), action],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: text),
                    const SizedBox(width: 16),
                    action,
                  ],
                ),
        ),
      );
    }

    return Panel(
      title: 'Reset and uninstall',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (nodeUp) ...[
            const Notice(
              tone: Tone.info,
              title: 'The node is running',
              message: 'Stop it from Node before resetting anything here.',
            ),
            const SizedBox(height: 16),
          ],
          row(
            title: 'Reset app settings',
            body:
                'Forgets this app\'s choices (network, folders, options) and '
                'shows the setup wizard again. Floresta and your node data '
                'stay.',
            button: 'Reset settings…',
            busyLabel: 'Resetting…',
            scope: ResetScope.settings,
            onPressed: nodeUp ? null : () => run(() => _resetSettings(service)),
          ),
          row(
            title: 'Remove the Floresta this app installed',
            body: managed
                ? 'Deletes the florestad copies in ${paths.versions.path}. A '
                      'florestad you chose or built yourself is not touched, '
                      'and neither is your node data.'
                : 'This app has not installed Floresta on this computer.',
            button: 'Remove Floresta…',
            busyLabel: 'Removing…',
            scope: ResetScope.managedFloresta,
            onPressed: nodeUp || !managed
                ? null
                : () => run(() => _removeFloresta(service)),
          ),
          row(
            title: 'Delete node data for ${settings.network.label}',
            body:
                'Removes the chain state, block filters, the watch-only '
                'wallet and the log in $dataDir. Floresta has to sync again, '
                'and watched wallets must be added again.',
            button: 'Delete node data…',
            busyLabel: 'Deleting…',
            scope: ResetScope.chainData,
            danger: true,
            onPressed: nodeUp
                ? null
                : () => run(() => _deleteData(service, dataDir)),
          ),
          const Divider(),
          const SizedBox(height: 12),
          Text('Uninstalling the app', style: context.text.titleSmall),
          const SizedBox(height: 4),
          Text(
            'Quit the app and move it to the Trash. That never deletes '
            'anything else; to remove everything, first use the actions above, '
            'then delete these folders yourself:',
            style: context.text.bodySmall,
          ),
          const SizedBox(height: 8),
          KeyValueRow('App data', paths.root.path, mono: true),
          KeyValueRow('Node data', dataDir, mono: true),
        ],
      ),
    );
  }

  /// Runs [work] as [scope]: the buttons stay disabled until it ends.
  Future<T> _during<T>(ResetScope scope, Future<T> Function() work) async {
    setState(() => _busy = scope);
    try {
      return await work();
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _resetSettings(AppResetService service) async {
    final ok = await confirm(
      context,
      title: 'Reset app settings?',
      message:
          'The network, folder and option choices are forgotten and the '
          'setup wizard opens. Floresta and the node data are kept.',
      confirmLabel: 'Reset settings',
    );
    if (!ok || !mounted) return;
    final result = await _during(ResetScope.settings, service.resetSettings);
    if (!mounted) return;
    result.fold((f) => showFailure(context, f), (_) {
      ref
        ..invalidate(settingsControllerProvider)
        ..invalidate(installationDetectionProvider)
        ..invalidate(walletRescanProvider);
      context.go('/welcome');
    });
  }

  Future<void> _removeFloresta(AppResetService service) async {
    final ok = await confirm(
      context,
      title: 'Remove the installed Floresta?',
      message:
          'Deletes ${ref.read(appPathsProvider).versions.path}. You can '
          'install it again from Installation. Your node data is kept.',
      confirmLabel: 'Remove Floresta',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final result = await _during(
      ResetScope.managedFloresta,
      service.removeManagedFloresta,
    );
    if (!mounted) return;
    result.fold((f) => showFailure(context, f), (_) {
      ref.invalidate(installationDetectionProvider);
      showMessage(context, 'The installed Floresta was removed.');
    });
  }

  Future<void> _deleteData(AppResetService service, String dataDir) async {
    final plan = service.chainDataIn(dataDir);
    if (plan.getLeft().toNullable() case final f?) {
      showFailure(context, f);
      return;
    }
    final names = plan.getOrElse((_) => const []);
    if (names.isEmpty) {
      // Not an error: never created, or already deleted.
      showMessage(
        context,
        'There is no node data in $dataDir to delete. Floresta creates it '
        'again the next time it starts.',
      );
      return;
    }
    final ok = await confirm(
      context,
      title: 'Delete the node data?',
      message:
          'This permanently deletes ${names.join(', ')} from $dataDir:\n\n'
          '• the validated chain state, so Floresta syncs again;\n'
          '• the compact block filters, downloaded again;\n'
          '• the watch-only wallet: watched descriptors must be added '
          'again (no keys are stored, so no funds are affected).\n\n'
          'Other files in that folder are kept.',
      confirmLabel: 'Delete node data',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final result = await _during(
      ResetScope.chainData,
      () => service.deleteChainData(dataDir),
    );
    if (!mounted) return;
    result.fold(
      (f) => showFailure(context, f),
      (deleted) => showMessage(
        context,
        'Deleted ${deleted.length} items from $dataDir.',
      ),
    );
  }
}
