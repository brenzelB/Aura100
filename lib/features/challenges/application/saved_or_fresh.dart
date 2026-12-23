import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What one provider remembers between builds, for one account.
class SavedSlot<T> {
  /// The last value the server confirmed, or the one read from disk.
  T? known;

  /// A late answer, handed to the very next build.
  T? _arrived;
}

/// Prefers the server, but never keeps a player waiting for it when this
/// device already knows something to show.
///
/// The client retries a dead connection for several seconds before it
/// gives up. After [patience] the saved value goes on screen instead, and
/// a late answer replaces it as soon as it is there.
///
/// [otherwise] stands in when the device is offline and nothing is saved;
/// without it the error goes through.
Future<T> freshOrSaved<T extends Object>(
  Ref<Object?> ref,
  SavedSlot<T> slot, {
  required Future<T> Function() fetch,
  required Future<T?> Function() readSaved,
  required void Function(T value) save,
  required bool Function(Object error) isOffline,
  T? otherwise,
  Duration patience = const Duration(seconds: 2),
}) async {
  final arrived = slot._arrived;
  if (arrived != null) {
    slot._arrived = null;
    return arrived;
  }

  var disposed = false;
  ref.onDispose(() => disposed = true);

  final request = fetch().then((value) {
    slot.known = value;
    save(value);
    return value;
  });
  // Handled below; without this a failure during the disk read would
  // surface as an uncaught error.
  request.ignore();

  final saved = slot.known ??= await readSaved();
  if (saved == null) {
    try {
      return await request;
    } catch (error) {
      if (otherwise != null && isOffline(error)) return otherwise;
      rethrow;
    }
  }

  final expired = Completer<T?>();
  final timer = Timer(patience, () => expired.complete(null));
  try {
    final first = await Future.any<T?>([request, expired.future]);
    if (first != null) return first;
  } catch (error) {
    if (isOffline(error)) return saved;
    rethrow;
  } finally {
    timer.cancel();
  }

  unawaited(request.then((value) {
    if (disposed) return;
    slot._arrived = value;
    ref.invalidateSelf();
  }, onError: (_) {}));
  return saved;
}
