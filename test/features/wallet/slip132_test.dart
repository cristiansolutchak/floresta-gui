import 'package:blockchain_utils/blockchain_utils.dart'
    hide Either, Left, Right;
import 'package:floresta_desktop/features/settings/domain/bitcoin_network.dart';
import 'package:floresta_desktop/features/wallet/data/descriptor_checksum.dart';
import 'package:floresta_desktop/features/wallet/data/single_sig_descriptor_parser.dart';
import 'package:floresta_desktop/features/wallet/data/slip132.dart';
import 'package:floresta_desktop/features/wallet/domain/descriptor_input.dart';
import 'package:floresta_desktop/features/wallet/domain/wallet_account.dart';
import 'package:flutter_test/flutter_test.dart';

// Public keys only. Test vectors from upstream
// `crates/floresta-watch-only/src/descriptor/slip132.rs` (3a47993).
const _zpub =
    'zpub6rFvSvP5VbpXwej2L5WseLfxfdUzSczs9DK9v9mpXgXNqjFhtfUTRGkQKr7sXKNyrrzhd2LCysGqts1oT3b1PJji16xWzcmNMfhmZ8kkLZ1';
const _ypub =
    'ypub6XmBfjfmuYD1bjv5RCEHU8jD1NPGZh6NRTGDB8ndQsd7MPnzhDhAsdrF9sK8Z4G9FvcFBHoGsZqhsDHtenca3K5QigYWVKXvkAx6HBxVGYM';
const _vpub =
    'vpub5Zrsj9pYeJLwTfggbSQYZDdpEpZ4M1qB1EUKfXB9bjsookSNjM6c6eFTYfjb8KcGJV4ZqAYScBvC7hyDbbWKCHVcC6RETNJUfwUFvnHJM8Y';
const _upub =
    'upub5E3Vhaq9uVmz426B5FME1csAY8tvQ8vRqt7WnGyiJ4CoknpyM2WJk4B6uSh2kud3r8RJHTzS5jLFnWNRThKZyew6tDX2eXGMyTvfa8AVwyK';
const _zpubMultisig =
    'Zpub6ySh7n8wDV8CMJRvG3cmVFk23e2eZe6FYSCjQ1HttsDaYXTfrZ5rdE6psjHk476FLe8nLNbPEduWvdU9XCSEuzJiPNj63hm871qsqUVx7kC';

void main() {
  const parser = SingleSigDescriptorParser();

  /// Same key: everything after the four version bytes is identical.
  void expectSameKey(String slip132, String bip32) {
    expect(
      Base58Decoder.checkDecode(bip32).sublist(4),
      Base58Decoder.checkDecode(slip132).sublist(4),
    );
  }

  group('bare keys become account descriptors', () {
    test('zpub: native SegWit on mainnet', () {
      final r = parser.parseAccount(_zpub, BitcoinNetwork.bitcoin);
      final pair = r.getOrElse((f) => fail(f.message));
      expect(pair.external.scriptType, ScriptType.wpkh);
      expect(pair.external.value, startsWith('wpkh(xpub'));
      expect(pair.external.value, contains('/0/*)#'));
      expect(pair.internal.value, contains('/1/*)#'));
      expect(pair.external.extendedKey, startsWith('xpub'));
      expectSameKey(_zpub, pair.external.extendedKey);
    });

    test('ypub: nested SegWit on mainnet', () {
      final pair = parser
          .parseAccount(_ypub, BitcoinNetwork.bitcoin)
          .getOrElse((f) => fail(f.message));
      expect(pair.external.scriptType, ScriptType.shWpkh);
      expect(pair.external.value, startsWith('sh(wpkh(xpub'));
      expectSameKey(_ypub, pair.external.extendedKey);
    });

    test('vpub and upub become tpub on a test network', () {
      final v = parser
          .parseAccount(_vpub, BitcoinNetwork.signet)
          .getOrElse((f) => fail(f.message));
      expect(v.external.value, startsWith('wpkh(tpub'));
      expectSameKey(_vpub, v.external.extendedKey);
      final u = parser
          .parseAccount(_upub, BitcoinNetwork.signet)
          .getOrElse((f) => fail(f.message));
      expect(u.external.value, startsWith('sh(wpkh(tpub'));
    });

    test('a test-network key is still refused on mainnet', () {
      expect(
        parser.parseAccount(_vpub, BitcoinNetwork.bitcoin).isLeft(),
        isTrue,
      );
    });

    test('BIP-84 vector: the zpub of "abandon … about" is its xpub', () {
      // BIP-84 test vector, account 0 (m/84'/0'/0').
      const zpub =
          'zpub6rFR7y4Q2AijBEqTUquhVz398htDFrtymD9xYYfG1m4wAcvPhXNfE3EfH1r1ADqtfSdVCToUG868RvUUkgDKf31mGDtKsAYz2oz2AGutZYs';
      final out = Slip132.normalize(zpub).getOrElse((f) => fail(f.message));
      expect(
        out,
        'wpkh(xpub6CatWdiZiodmUeTDp8LT5or8nmbKNcuyvz7WyksVFkKB4RHwCD3XyuvPEbvqAQY3rAPshWcMLoP2fMFMKHPJ4ZeZXYVUhLv1VMrjPC7PW6V/<0;1>/*)',
      );
    });
  });

  group('keys inside a descriptor', () {
    test('a zpub inside wpkh(), with origin and checksum, is accepted', () {
      const body = 'wpkh([d34db33f/84h/0h/0h]$_zpub/<0;1>/*)';
      final written = '$body#${DescriptorChecksum.compute(body)}';
      final pair = parser
          .parseAccount(written, BitcoinNetwork.bitcoin)
          .getOrElse((f) => fail(f.message));
      expect(pair.external.value, startsWith('wpkh([d34db33f/84h/0h/0h]xpub'));
      // The checksum is recomputed for what is sent.
      final sent = pair.external.value.split('#');
      expect(sent[1], DescriptorChecksum.compute(sent[0]));
    });

    test('the checksum is checked on what was written', () {
      const body = 'wpkh($_zpub/<0;1>/*)';
      final r = parser.parseAccount('$body#aaaaaaaa', BitcoinNetwork.bitcoin);
      expect(r.isLeft(), isTrue);
    });

    test('a zpub inside another script type is refused', () {
      final r = parser.parseAccount(
        'pkh($_zpub/<0;1>/*)',
        BitcoinNetwork.bitcoin,
      );
      expect(r.isLeft(), isTrue);
      expect(
        r.swap().getOrElse((_) => fail('expected a failure')).message,
        contains('native SegWit'),
      );
    });

    test('xpub descriptors are unchanged', () {
      expect(
        Slip132.normalize('wpkh(xpubABC/<0;1>/*)').getOrElse((_) => ''),
        'wpkh(xpubABC/<0;1>/*)',
      );
    });
  });

  group('refused', () {
    test('multisig keys', () {
      expect(
        parser.parseAccount(_zpubMultisig, BitcoinNetwork.bitcoin).isLeft(),
        isTrue,
      );
      expect(
        parser
            .parseAccount('wsh($_zpubMultisig/<0;1>/*)', BitcoinNetwork.bitcoin)
            .isLeft(),
        isTrue,
      );
    });

    test('a key with a bad checksum', () {
      final broken = '${_zpub.substring(0, _zpub.length - 1)}2';
      expect(
        parser.parseAccount(broken, BitcoinNetwork.bitcoin).isLeft(),
        isTrue,
      );
    });
  });

  group('DescriptorInput', () {
    test('lets a bare zpub or ypub through to the parser', () {
      expect(DescriptorInput.parse(_zpub).isRight(), isTrue);
      expect(DescriptorInput.parse(_ypub).isRight(), isTrue);
    });

    test('still refuses a bare xpub, and says why', () {
      final r = DescriptorInput.parse(
        'xpub6CPimhNogJosVzpueNmrWEfSHc2YTXG1ZyE6TBV4Nx6UxZ7zKSGYv9hKxNjiFY5o1vz7QeZa2m6vQmyndDrkECk8cShWYWxe1gqa1xJEkgs',
      );
      expect(r.isLeft(), isTrue);
      expect(
        r.swap().getOrElse((_) => fail('expected a failure')).message,
        contains('address type'),
      );
    });
  });
}
