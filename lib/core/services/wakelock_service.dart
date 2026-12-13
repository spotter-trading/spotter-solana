import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Abstraction around screen wake lock so Session Mode can keep the display
/// awake during a trading session while remaining testable in widget tests.
abstract interface class WakelockService {
  Future<void> enable();
  Future<void> disable();
}

class DeviceWakelockService implements WakelockService {
  const DeviceWakelockService();

  @override
  Future<void> enable() async {
    try {
      await WakelockPlus.enable();
    } on PlatformException {
      // Ignore in headless test environments.
    } on MissingPluginException {
      // Ignore in headless test environments.
    }
  }

  @override
  Future<void> disable() async {
    try {
      await WakelockPlus.disable();
    } on PlatformException {
      // Ignore in headless test environments.
    } on MissingPluginException {
      // Ignore in headless test environments.
    }
  }
}
