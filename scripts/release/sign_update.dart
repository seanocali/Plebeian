// Signs a release artifact for the Sparkle/WinSparkle appcast with EdDSA.
//
// Set SPARKLE_PUBLIC_KEY for both commands. Use a disposable build checkout.
// Before compiling: dart run scripts/release/sign_update.dart --configure windows|macos
// After packaging: dart run scripts/release/sign_update.dart <file> <private_key.pem>
//
// The key file holds the base64 32-byte Ed25519 seed (the SPARKLE_PRIVATE_KEY
// secret), optionally wrapped in PEM BEGIN/END lines. Prints
// `sparkle:edSignature="..." length="..."` like Sparkle's own sign_update.
//
// Kept in-repo because upstream auto_updater 2.x signs Windows updates with
// WinSparkle's legacy DSA script and macOS ones with Sparkle's binary, which
// takes its key differently; one pure-Dart signer covers both release jobs.
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

String _publicKey() {
  final key = Platform.environment['SPARKLE_PUBLIC_KEY'] ?? '';
  final bytes = base64.decode(key);
  if (bytes.length != 32 || base64.encode(bytes) != key) {
    throw const FormatException('SPARKLE_PUBLIC_KEY must be a base64-encoded Ed25519 public key.');
  }
  return key;
}

// Run only in the disposable build checkout, before compiling the native app.
void _configure(String platform) {
  final key = _publicKey();
  final (path, marker, resource) = switch (platform) {
    'windows' => ('windows/runner/Runner.rc', '// PLEBEIAN_SPARKLE_PUBLIC_KEY', 'EdDSAPub EDDSA {"$key"}'),
    'macos' => (
      'macos/Runner/Info.plist',
      '<!-- PLEBEIAN_SPARKLE_PUBLIC_KEY -->',
      '<key>SUPublicEDKey</key><string>$key</string>',
    ),
    _ => throw const FormatException('Expected windows or macos'),
  };
  final file = File(path);
  final source = file.readAsStringSync();
  if (source.contains(resource)) return;
  if (!source.contains(marker)) throw FormatException('Missing key marker in $path');
  file.writeAsStringSync(source.replaceFirst(marker, resource));
}

Future<List<int>> _readSeed(String keyPath) async {
  final file = File(keyPath);
  if (!file.existsSync()) {
    throw FormatException('Private key file not found: $keyPath');
  }
  final body = (await file.readAsString())
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty && !line.startsWith('-----'))
      .join();
  final seed = base64.decode(body);
  if (seed.length != 32) {
    throw FormatException('Expected a 32-byte Ed25519 seed, got ${seed.length} bytes');
  }
  return seed;
}

Future<void> main(List<String> args) async {
  if (args.length != 2) {
    stderr.writeln(
      'Usage: dart run scripts/release/sign_update.dart <file> <private_key.pem> | --configure windows|macos',
    );
    exitCode = 64;
    return;
  }
  try {
    if (args[0] == '--configure') {
      _configure(args[1]);
      return;
    }
    final artifact = File(args[0]);
    if (!artifact.existsSync()) {
      throw FormatException('File not found: ${args[0]}');
    }
    final bytes = await artifact.readAsBytes();
    final algorithm = Ed25519();
    final keyPair = await algorithm.newKeyPairFromSeed(await _readSeed(args[1]));
    if (base64.encode((await keyPair.extractPublicKey()).bytes) != _publicKey()) {
      throw const FormatException('The signing key does not match SPARKLE_PUBLIC_KEY.');
    }
    final signature = await algorithm.sign(bytes, keyPair: keyPair);
    stdout.writeln('sparkle:edSignature="${base64.encode(signature.bytes)}" length="${bytes.length}"');
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    exitCode = 1;
  }
}
