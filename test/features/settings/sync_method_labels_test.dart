import 'package:floresta_desktop/features/settings/domain/bitcoin_network.dart';
import 'package:floresta_desktop/features/settings/domain/node_settings.dart';
import 'package:floresta_desktop/features/settings/presentation/sync_method_labels.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // A user read "320,000 blocks in 16 minutes" next to the mainnet default
  // as "under an hour"; on mainnet it took about 22 hours at 10 MB/s.
  test('the signet timing is shown only for signet', () {
    final signet = SyncMethodLabels.description(
      SyncMethod.swiftSync,
      BitcoinNetwork.signet,
    );
    final mainnet = SyncMethodLabels.description(
      SyncMethod.swiftSync,
      BitcoinNetwork.bitcoin,
    );
    expect(signet, contains('Measured on signet'));
    expect(mainnet, isNot(contains('signet')));
    expect(mainnet, contains('expect many hours'));
  });
}
