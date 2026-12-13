/// Optional biometric / device passcode app lock backed by `local_auth`.
library;

import 'package:local_auth/local_auth.dart';

abstract interface class AppLockService {
  /// Whether this device supports biometric or device-credential unlock.
  Future<bool> isDeviceSupported();

  /// Prompts the user to unlock Spotter. Returns `true` on success.
  Future<bool> authenticate({required String reason});
}

final class LocalAuthAppLockService implements AppLockService {
  LocalAuthAppLockService({LocalAuthentication? auth})
      : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<bool> isDeviceSupported() async {
    try {
      return await _auth.isDeviceSupported();
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> authenticate({required String reason}) async {
    try {
      return await _auth.authenticate(localizedReason: reason);
    } on Object {
      return false;
    }
  }
}
