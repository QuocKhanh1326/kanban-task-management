import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/errors/failures.dart';
import '../../domain/entities/app_notification.dart';
import '../../domain/repositories/notification_repository.dart';
import 'notification_event.dart';
import 'notification_state.dart';

// Sở hữu danh sách và một đăng ký thông báo theo tài khoản.
class NotificationBloc extends Bloc<NotificationEvent, NotificationState> {
  final NotificationRepository repository;
  NotificationSubscription? _subscription;
  Future<void> _retiring = Future<void>.value();
  String? _currentUserId;
  int _loadVersion = 0, _channelVersion = 0;
  final Map<String, int> _remoteVersions = {};
  final Map<String, AppNotification?> _duringLoad = {};
  bool _loading = false, _closing = false;

  NotificationBloc({required this.repository})
    : super(const NotificationInitial()) {
    on<LoadNotifications>(_onLoadNotifications);
    on<NotificationMutation>(
      _onMutation,
      transformer: (events, mapper) => events.asyncExpand(mapper),
    );
    on<NotificationReceivedRealtime>(
      (event, emit) => _receive(event.notification, emit),
    );
    on<NotificationUpdatedRealtime>(
      (event, emit) => _receive(event.notification, emit),
    );
    on<NotificationDeletedRealtime>((event, emit) {
      _remoteVersions.update(event.id, (value) => value + 1, ifAbsent: () => 1);
      if (_loading) _duringLoad[event.id] = null;
      final current = state;
      if (current is NotificationLoaded) {
        emit(
          current.copyWith(
            notifications: current.notifications
                .where((n) => n.id != event.id)
                .toList(),
          ),
        );
      }
    });
    on<NotificationFilterChanged>((event, emit) {
      final current = state;
      if (current is NotificationLoaded) {
        emit(current.copyWith(currentFilter: event.filter));
      }
    });
    on<NotificationSubscribeRequested>(
      (event, emit) => _subscribeRealtime(event.userId),
    );
    on<NotificationUnsubscribeRequested>(
      (event, emit) => _unsubscribeRealtime(),
    );
  }

  Future<void> _onLoadNotifications(
    LoadNotifications event,
    Emitter<NotificationState> emit,
  ) async {
    final version = ++_loadVersion;
    final account =
        event.userId ?? repository.currentAccountId ?? _currentUserId;
    final previous = state;
    final filter = previous is NotificationLoaded
        ? previous.currentFilter
        : 'all';
    if (account != _currentUserId) {
      _unsubscribeRealtime();
      _currentUserId = account;
      _remoteVersions.clear();
    }
    _loading = true;
    _duringLoad.clear();
    emit(const NotificationLoading());
    if (account != null && account.isNotEmpty) _subscribeRealtime(account);
    final result = await repository.getNotifications(account);
    if (emit.isDone || version != _loadVersion) return;
    _loading = false;
    result.fold(
      (failure) {
        emit(
          previous is NotificationLoaded &&
                  previous.notifications.every((n) => n.userId == account)
              ? previous.copyWith(errorMessage: failure.message)
              : NotificationError(failure.message),
        );
      },
      (items) {
        final merged = {for (final item in items) item.id: item};
        for (final entry in _duringLoad.entries) {
          final item = entry.value;
          if (item == null) {
            merged.remove(entry.key);
          } else {
            merged[entry.key] = item;
          }
        }
        emit(
          NotificationLoaded(
            notifications: merged.values.toList(),
            currentFilter: filter,
          ),
        );
      },
    );
    _duringLoad.clear();
  }

  void _receive(AppNotification item, Emitter<NotificationState> emit) {
    if (_currentUserId != null && item.userId != _currentUserId) return;
    _remoteVersions.update(item.id, (value) => value + 1, ifAbsent: () => 1);
    if (_loading) _duringLoad[item.id] = item;
    final current = state;
    if (current is! NotificationLoaded) return;
    final items = [...current.notifications];
    final index = items.indexWhere((n) => n.id == item.id);
    if (index < 0) {
      items.add(item);
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } else {
      items[index] = item;
    }
    emit(current.copyWith(notifications: items));
  }

  Future<void> _onMutation(
    NotificationMutation event,
    Emitter<NotificationState> emit,
  ) async {
    final before = state;
    if (before is! NotificationLoaded) return;
    final account = _currentUserId;
    final version = _loadVersion;
    final affected = before.notifications
        .where(
          (n) =>
              event is MarkAllAsRead ||
              n.id ==
                  (event is MarkAsRead
                      ? event.id
                      : (event as DeleteNotification).id),
        )
        .toList();
    final remoteVersions = {
      for (final item in affected) item.id: _remoteVersions[item.id] ?? 0,
    };
    emit(
      before.copyWith(
        notifications: before.notifications
            .where((n) => event is! DeleteNotification || n.id != event.id)
            .map(
              (n) => affected.any((a) => a.id == n.id)
                  ? n.copyWith(isRead: true)
                  : n,
            )
            .toList(),
      ),
    );
    Either<Failure, void> result;
    try {
      result = event is MarkAsRead
          ? await repository.markAsRead(event.id)
          : event is MarkAllAsRead
          ? await repository.markAllAsRead(event.userId ?? account)
          : await repository.deleteNotification(
              (event as DeleteNotification).id,
            );
    } on Failure catch (failure) {
      result = Left(failure);
    } catch (_) {
      result = const Left(ServerFailure('Không thể lưu thay đổi thông báo.'));
    }
    if (emit.isDone || account != _currentUserId || version != _loadVersion) {
      return;
    }
    result.fold((failure) {
      final current = state;
      if (current is! NotificationLoaded) return;
      final items = [...current.notifications];
      for (final item in affected) {
        if ((_remoteVersions[item.id] ?? 0) != remoteVersions[item.id]) {
          continue;
        }
        final index = items.indexWhere((n) => n.id == item.id);
        if (index >= 0) {
          items[index] = item;
        } else if (event is DeleteNotification) {
          items.add(item);
        }
      }
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      emit(
        current.copyWith(notifications: items, errorMessage: failure.message),
      );
    }, (_) {});
  }

  void _subscribeRealtime(String userId) {
    if (_currentUserId == userId && _subscription != null) return;
    _unsubscribeRealtime();
    _currentUserId = userId;
    final generation = _channelVersion;
    unawaited(
      _retiring.then((_) {
        if (_closing ||
            isClosed ||
            generation != _channelVersion ||
            userId != _currentUserId) {
          return;
        }
        bool current() =>
            !_closing &&
            !isClosed &&
            generation == _channelVersion &&
            userId == _currentUserId;
        _subscription = repository.subscribeToNotifications(
          userId: userId,
          onInserted: (n) {
            if (current()) add(NotificationReceivedRealtime(n));
          },
          onUpdated: (n) {
            if (current()) add(NotificationUpdatedRealtime(n));
          },
          onDeleted: (id) {
            if (current()) add(NotificationDeletedRealtime(id));
          },
        );
      }),
    );
  }

  void _unsubscribeRealtime() {
    ++_channelVersion;
    final subscription = _subscription;
    _subscription = null;
    _currentUserId = null;
    if (subscription != null) {
      _retiring = _retiring
          .then((_) => repository.unsubscribe(subscription))
          .catchError((Object _) {});
    }
  }

  @override
  Future<void> close() async {
    _closing = true;
    ++_loadVersion;
    _unsubscribeRealtime();
    await _retiring;
    await super.close();
  }
}
