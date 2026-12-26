import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lichess_mobile/src/model/notifications/notifications.dart';
import 'package:lichess_mobile/src/service/notification_service.dart';

/// A provider for [RecapService].
final recapServiceProvider = Provider<RecapService>((Ref ref) {
  final service = RecapService(ref);
  ref.onDispose(service.dispose);
  return service;
}, name: 'recapServiceProvider');

class RecapService(final Ref ref) {
  StreamSubscription<ParsedLocalNotification>? _notificationResponseSubscription;

  void start() {
    _notificationResponseSubscription = NotificationService.responseStream.listen((data) {
      final (_, notification) = data;
      switch (notification) {
        case RecapNotification():
          break;
        case _:
          break;
      }
    });
  }

  void dispose() {
    _notificationResponseSubscription?.cancel();
  }
}
