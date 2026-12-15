import 'dart:convert';

import 'package:flutter/services.dart';

import '../features/places/places_repository.dart';

enum LocationAccess { denied, whileInUse, always, unknown }

/// Bridge to the Kotlin geofencing integration (GeofencingClient from Google
/// Play services). Location is evaluated by the OS; the app never records a
/// location history.
class GeofenceService {
  GeofenceService(this.places, {MethodChannel? channel}) : _ch = channel ?? const MethodChannel('pk.zahi.life/geofence');
  final PlacesRepository places;
  final MethodChannel _ch;

  Future<bool> isSupported() async {
    try {
      return await _ch.invokeMethod<bool>('isAvailable') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<LocationAccess> access() async {
    try {
      final s = await _ch.invokeMethod<String>('locationAccess');
      return LocationAccess.values.firstWhere((v) => v.name == s, orElse: () => LocationAccess.unknown);
    } on MissingPluginException {
      return LocationAccess.unknown;
    }
  }

  /// Re-registers every active geofence with the OS (replaces previous set).
  Future<String> syncWithOs() async {
    await importEvents();
    final payload = await places.nativePayload();
    try {
      return await _ch.invokeMethod<String>('sync', {'fences': payload}) ?? 'unknown';
    } on MissingPluginException {
      return 'unsupported';
    } on PlatformException catch (e) {
      return 'error:${e.code}';
    }
  }

  Future<int> importEvents() async {
    try {
      final raw = await _ch.invokeMethod<String>('drainEvents');
      if (raw == null || raw.isEmpty) return 0;
      final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      return await places.importNativeEvents(list);
    } on MissingPluginException {
      return 0;
    } on FormatException {
      return 0;
    }
  }

  Future<void> openBatterySettings() async {
    try {
      await _ch.invokeMethod('openBatterySettings');
    } on MissingPluginException {
      // not available on this platform
    }
  }
}
