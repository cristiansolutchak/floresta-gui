import 'package:blockchain_utils/blockchain_utils.dart'
    hide Either, Left, Right;
import 'package:fpdart/fpdart.dart';

import '../../../core/errors/failure.dart';
import '../domain/wallet_account.dart';

/// SLIP-132 extended public keys (`ypub`, `zpub`, `upub`, `vpub`), which
/// wallets such as Electrum export instead of a descriptor.
///
/// A SLIP-132 key is a BIP-32 key whose four version bytes also name the
/// address type. florestad accepts them only at startup (`--wallet-xpub`,
/// `crates/floresta-watch-only/src/descriptor/slip132.rs` at `3a47993`);
/// its `loaddescriptor` takes plain `xpub`/`tpub` only. So the app
/// re-encodes the key with the `xpub`/`tpub` version and states the address
/// type in the descriptor, exactly as upstream's
/// `generate_descriptor_from_xpub` does. Version bytes are upstream's.
abstract final class Slip132 {
  static const _xpub = [0x04, 0x88, 0xB2, 0x1E];
  static const _tpub = [0x04, 0x35, 0x87, 0xCF];

  /// Version bytes → (BIP-32 version, address type it implies).
  static const _single = <String, (List<int>, ScriptType)>{
    '049d7cb2': (_xpub, ScriptType.shWpkh), // ypub
    '04b24746': (_xpub, ScriptType.wpkh), // zpub
    '044a5262': (_tpub, ScriptType.shWpkh), // upub
    '045f1cf6': (_tpub, ScriptType.wpkh), // vpub
  };

  /// Ypub, Zpub, Upub, Vpub: keys of a multisig wallet.
  static const _multisig = {'0295b43f', '02aa7ed3', '024289ef', '02575483'};

  static const _base58 = '[1-9A-HJ-NP-Za-km-z]';

  /// A SLIP-132 public key anywhere in a descriptor.
  static final _anyKey = RegExp('(?:[yuvz]pub|[YZUV]pub)$_base58{100,}');

  /// A whole input that is only a single-sig SLIP-132 key.
  static final _bareKey = RegExp('^[yzuv]pub$_base58{100,}\$');

  /// True when [input] is a bare `ypub`/`zpub`/`upub`/`vpub`.
  static bool isBareKey(String input) => _bareKey.hasMatch(input.trim());

  /// [input] with every SLIP-132 key re-encoded as `xpub`/`tpub`, or, for a
  /// bare key, the account descriptor it stands for
  /// (`wpkh(xpub…/<0;1>/*)`, `sh(wpkh(xpub…/<0;1>/*))`). Input without one
  /// is returned unchanged.
  ///
  /// Fails on a multisig key, a key with a bad checksum, or a descriptor
  /// whose address type contradicts its key (a `zpub` inside `pkh()`).
  static Either<Failure, String> normalize(String input) {
    final text = input.trim();
    if (_bareKey.hasMatch(text)) {
      return _convert(text).map(
        (k) => switch (k.type) {
          ScriptType.shWpkh => 'sh(wpkh(${k.key}/<0;1>/*))',
          _ => 'wpkh(${k.key}/<0;1>/*)',
        },
      );
    }
    final found = _anyKey.allMatches(text).toList();
    if (found.isEmpty) return Right(text);

    final buffer = StringBuffer();
    var from = 0;
    for (final m in found) {
      final converted = _convert(m[0]!);
      if (converted case Left(:final value)) return Left(value);
      final k = converted.getOrElse((_) => throw StateError('unreachable'));
      if (!_matches(text, k.type)) {
        return Left(
          ValidationFailure(
            'This key is for ${_label(k.type)} addresses, but the '
            'descriptor describes another address type.',
            recovery:
                'Use ${_template(k.type)}, or paste the key alone and the '
                'app builds the descriptor.',
          ),
        );
      }
      buffer
        ..write(text.substring(from, m.start))
        ..write(k.key);
      from = m.end;
    }
    buffer.write(text.substring(from));
    return Right(buffer.toString());
  }

  static Either<Failure, ({String key, ScriptType type})> _convert(String key) {
    final List<int> payload;
    try {
      payload = Base58Decoder.checkDecode(key);
    } catch (_) {
      return const Left(
        ValidationFailure(
          'The extended public key is invalid.',
          recovery: 'Copy it again from your wallet.',
        ),
      );
    }
    if (payload.length != 78) {
      return const Left(
        ValidationFailure('The extended public key is invalid.'),
      );
    }
    final version = BytesUtils.toHexString(payload.sublist(0, 4));
    if (_multisig.contains(version)) {
      return const Left(
        ValidationFailure(
          'This is a multisig wallet key (Ypub, Zpub, Upub or Vpub).',
          recovery: 'Only single-key wallets are supported.',
        ),
      );
    }
    final target = _single[version];
    if (target == null) {
      return const Left(
        ValidationFailure('The extended public key is invalid.'),
      );
    }
    final (bip32, type) = target;
    return Right((
      key: Base58Encoder.checkEncode([...bip32, ...payload.sublist(4)]),
      type: type,
    ));
  }

  /// The descriptor wraps the key the way its version says: `wpkh(` for
  /// zpub/vpub, `sh(wpkh(` for ypub/upub.
  static bool _matches(String descriptor, ScriptType type) => switch (type) {
    ScriptType.wpkh => descriptor.startsWith('wpkh('),
    ScriptType.shWpkh => descriptor.startsWith('sh(wpkh('),
    _ => false,
  };

  static String _label(ScriptType t) =>
      t == ScriptType.wpkh ? 'native SegWit' : 'nested SegWit';

  static String _template(ScriptType t) =>
      t == ScriptType.wpkh ? 'wpkh(…/<0;1>/*)' : 'sh(wpkh(…/<0;1>/*))';
}
