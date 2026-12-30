import 'dart:async';

import 'package:realtime_client/realtime_client.dart';

/// A WebSocket notification is only a hint. The normal authenticated pull
/// checks access and merges the documents against the SQLite shadow.
class LiveUpdates {
  final Future<void> Function() synchronize;
  LiveUpdates(this.synchronize);

  RealtimeClient? _client;
  String? _house;
  int _cursor = 0;
  Timer? _timer;
  int signals = 0;
  bool subscribed = false;

  void _request() {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 350), synchronize);
  }

  Future<void> watch({
    required String endpoint,
    required String publicKey,
    required String house,
    required String token,
    required int cursor,
    required bool pending,
  }) async {
    if (_house != house) stop();
    _cursor = cursor;
    if (pending) _request();
    if (_client != null) {
      await _client!.setAuth(token);
      return;
    }
    final uri = Uri.parse(endpoint);
    final socket = uri.replace(
      scheme: uri.scheme == 'https' ? 'wss' : 'ws',
      path: '/realtime/v1',
    );
    final client = RealtimeClient(
      socket.toString(),
      params: {'apikey': publicKey},
    );
    _house = house;
    _client = client;
    await client.setAuth(token);
    if (client != _client) return;
    client
        .channel('family:$house')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'family_revisions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'house',
            value: house,
          ),
          callback: (payload) {
            if (_client != client || payload.newRecord['house'] != house) {
              return;
            }
            final revision = payload.newRecord['revision'];
            if (revision is int && revision > _cursor) {
              signals++;
              _request();
            }
          },
        )
        .subscribe((status, error) {
          if (_client != client) return;
          subscribed = status == RealtimeSubscribeStatus.subscribed;
          if (subscribed) _request(); // Catch up on reconnect.
        });
  }

  void stop() {
    _timer?.cancel();
    _house = null;
    subscribed = false;
    final client = _client;
    _client = null;
    if (client != null) unawaited(_close(client));
  }

  Future<void> _close(RealtimeClient client) async {
    try {
      await client.removeAllChannels();
    } on Object {
      await client.disconnect();
    }
  }
}
