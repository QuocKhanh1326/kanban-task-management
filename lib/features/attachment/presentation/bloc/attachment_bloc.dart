import 'dart:async';

import '../../../../core/database/app_database.dart';
import '../../../../core/services/offline_sync_events.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/errors/failures.dart';
import '../../domain/entities/attachment.dart';
import '../../domain/repositories/attachment_repository.dart';
import 'attachment_event.dart';
import 'attachment_state.dart';

// BLoC quản lý trạng thái tải lên, danh sách tệp đính kèm và ảnh bìa thẻ Kanban
class AttachmentBloc extends Bloc<AttachmentEvent, AttachmentState> {
  final AttachmentRepository repository;

  // Giới hạn dung lượng tệp quy chuẩn tại máy khách
  static const int maxCoverSizeBytes = 5 * 1024 * 1024; // 5MB
  static const int maxAttachmentSizeBytes = 20 * 1024 * 1024; // 20MB

  String? _currentCardId;
  List<Attachment> _currentAttachments = [];
  String? _currentCoverUrl;
  int _loadVersion = 0;
  int _cardVersion = 0;
  StreamSubscription<String?>? _syncSubscription;
  int _mutationsInProgress = 0;
  String? _pendingRefresh;

  AttachmentBloc({required this.repository})
    : super(const AttachmentInitial()) {
    on<UploadAttachmentEvent>(
      (event, emit) => _duringMutation(() => _onUploadAttachment(event, emit)),
    );
    on<UploadCoverImageEvent>(
      (event, emit) => _duringMutation(() => _onUploadCoverImage(event, emit)),
    );
    on<LoadAttachmentsEvent>(_onLoadAttachments);
    on<DeleteAttachmentEvent>(
      (event, emit) => _duringMutation(() => _onDeleteAttachment(event, emit)),
    );
    on<SetAsCoverEvent>(
      (event, emit) => _duringMutation(() => _onSetAsCover(event, emit)),
    );
    on<RemoveCoverEvent>(
      (event, emit) => _duringMutation(() => _onRemoveCover(event, emit)),
    );
    final account = AppDatabase.instance.accountId;
    _syncSubscription = OfflineSyncEvents.completions.stream.listen((id) {
      if (!isClosed &&
          id == account &&
          id == AppDatabase.instance.accountId &&
          _currentCardId != null) {
        add(LoadAttachmentsEvent(_currentCardId!, silent: true));
      }
    });
  }

  Future<void> _duringMutation(Future<void> Function() action) async {
    _mutationsInProgress++;
    try {
      await action();
    } finally {
      _mutationsInProgress--;
      final pending = _pendingRefresh;
      if (_mutationsInProgress == 0 && pending != null && !isClosed) {
        _pendingRefresh = null;
        if (pending == _currentCardId) {
          add(LoadAttachmentsEvent(pending, silent: true));
        }
      }
    }
  }

  @override
  Future<void> close() async {
    await _syncSubscription?.cancel();
    return super.close();
  }

  // Đồng bộ danh sách tệp và ảnh bìa khi chuyển thẻ hoặc khi trạng thái hiện tại là AttachmentLoaded
  void _syncStateWithCard(String cardId) {
    if (_currentCardId != cardId) {
      _cardVersion++;
      _currentCardId = cardId;
      _currentAttachments = [];
      _currentCoverUrl = null;
    }
    if (state is AttachmentLoaded) {
      final loadedState = state as AttachmentLoaded;
      _currentAttachments = List<Attachment>.from(loadedState.attachments);
      _currentCoverUrl = loadedState.coverUrl ?? _currentCoverUrl;
    }
  }

  // Xử lý sự kiện tải lên tệp đính kèm với kiểm tra dung lượng <= 20MB tại máy khách
  Future<void> _onUploadAttachment(
    UploadAttachmentEvent event,
    Emitter<AttachmentState> emit,
  ) async {
    _syncStateWithCard(event.cardId);
    final cardVersion = _cardVersion;
    _loadVersion++;
    emit(const AttachmentLoading());

    // 1. Kiểm tra kích thước tệp tại máy khách trước khi gọi mạng
    int fileSize = 0;
    try {
      fileSize = await event.file.length();
    } catch (_) {
      try {
        fileSize = event.file.lengthSync();
      } catch (_) {
        fileSize = 0;
      }
    }

    if (emit.isDone || cardVersion != _cardVersion) return;
    if (fileSize > maxAttachmentSizeBytes) {
      emit(
        const AttachmentFailureState(
          'Kích thước tệp vượt quá giới hạn 20MB. Vui lòng chọn tệp nhỏ hơn.',
        ),
      );
      return;
    }

    // 2. Gọi kho lưu trữ tải tệp và xử lý kết quả
    try {
      final result = await repository.uploadAttachment(
        boardId: event.boardId,
        cardId: event.cardId,
        file: event.file,
      );

      if (emit.isDone || cardVersion != _cardVersion) return;
      result.fold((failure) => emit(AttachmentFailureState(failure.message)), (
        attachment,
      ) {
        _currentAttachments.add(attachment);
        emit(
          AttachmentLoaded(
            List<Attachment>.from(_currentAttachments),
            coverUrl: _currentCoverUrl,
          ),
        );
      });
    } on Failure catch (failure) {
      if (emit.isDone || cardVersion != _cardVersion) return;
      emit(AttachmentFailureState(failure.message));
    } catch (_) {
      if (emit.isDone || cardVersion != _cardVersion) return;
      emit(
        const AttachmentFailureState(
          'Không thể tải tệp lên. Vui lòng kiểm tra kết nối mạng và thử lại.',
        ),
      );
    }
  }

  // Xử lý sự kiện tải lên ảnh bìa với kiểm tra dung lượng <= 5MB tại máy khách
  Future<void> _onUploadCoverImage(
    UploadCoverImageEvent event,
    Emitter<AttachmentState> emit,
  ) async {
    _syncStateWithCard(event.cardId);
    final cardVersion = _cardVersion;
    _loadVersion++;
    emit(const AttachmentLoading());

    // 1. Kiểm tra kích thước ảnh bìa tại máy khách trước khi gọi mạng
    int fileSize = 0;
    try {
      fileSize = await event.imageFile.length();
    } catch (_) {
      try {
        fileSize = event.imageFile.lengthSync();
      } catch (_) {
        fileSize = 0;
      }
    }

    if (emit.isDone || cardVersion != _cardVersion) return;
    if (fileSize > maxCoverSizeBytes) {
      emit(
        const AttachmentFailureState(
          'Kích thước ảnh bìa vượt quá giới hạn 5MB. Vui lòng chọn ảnh khác.',
        ),
      );
      return;
    }

    // 2. Gọi kho lưu trữ tải ảnh bìa và cập nhật
    try {
      final result = await repository.uploadCoverImage(
        boardId: event.boardId,
        cardId: event.cardId,
        imageFile: event.imageFile,
      );

      if (emit.isDone || cardVersion != _cardVersion) return;
      result.fold((failure) => emit(AttachmentFailureState(failure.message)), (
        coverUrl,
      ) {
        _currentCoverUrl = coverUrl;
        emit(AttachmentCoverUpdated(coverUrl));
      });
    } on Failure catch (failure) {
      if (emit.isDone || cardVersion != _cardVersion) return;
      emit(AttachmentFailureState(failure.message));
    } catch (_) {
      if (emit.isDone || cardVersion != _cardVersion) return;
      emit(
        const AttachmentFailureState(
          'Không thể tải ảnh bìa lên. Vui lòng thử lại.',
        ),
      );
    }
  }

  // Xử lý nạp danh sách tệp đính kèm của thẻ
  Future<void> _onLoadAttachments(
    LoadAttachmentsEvent event,
    Emitter<AttachmentState> emit,
  ) async {
    if (event.silent && _mutationsInProgress > 0) {
      _pendingRefresh = event.cardId;
      return;
    }
    _syncStateWithCard(event.cardId);
    final version = ++_loadVersion;
    if (!event.silent) emit(const AttachmentLoading());
    try {
      await for (final attachments in repository.watchAttachments(
        event.cardId,
      )) {
        if (emit.isDone || version != _loadVersion) return;
        _currentAttachments = List<Attachment>.from(attachments);
        emit(
          AttachmentLoaded(
            List<Attachment>.from(_currentAttachments),
            coverUrl: _currentCoverUrl,
          ),
        );
      }
    } on Failure catch (failure) {
      if (!emit.isDone && version == _loadVersion && !event.silent) {
        emit(AttachmentFailureState(failure.message));
      }
    } catch (_) {
      if (emit.isDone || version != _loadVersion || event.silent) return;
      emit(
        const AttachmentFailureState('Không thể tải danh sách tệp đính kèm.'),
      );
    }
  }

  // Xử lý xóa tệp đính kèm
  Future<void> _onDeleteAttachment(
    DeleteAttachmentEvent event,
    Emitter<AttachmentState> emit,
  ) async {
    if (state is AttachmentLoaded) {
      final loadedState = state as AttachmentLoaded;
      _currentAttachments = List<Attachment>.from(loadedState.attachments);
      _currentCoverUrl = loadedState.coverUrl ?? _currentCoverUrl;
    }
    final cardVersion = _cardVersion;
    final cardId = event.cardId ?? _currentCardId;
    if (cardId == null ||
        (_currentCardId != null && _currentCardId != cardId)) {
      return;
    }
    _loadVersion++;
    emit(const AttachmentLoading());
    try {
      final result = await repository.deleteAttachment(
        attachmentId: event.attachmentId,
        storagePath: event.storagePath,
        cardId: cardId,
      );
      if (emit.isDone || cardVersion != _cardVersion) return;
      result.fold((failure) => emit(AttachmentFailureState(failure.message)), (
        coverCleared,
      ) {
        if (coverCleared) {
          _currentCoverUrl = null;
          emit(const AttachmentCoverUpdated(''));
        }
        _currentAttachments.removeWhere(
          (item) => item.id == event.attachmentId,
        );
        emit(
          AttachmentLoaded(
            List<Attachment>.from(_currentAttachments),
            coverUrl: _currentCoverUrl,
          ),
        );
      });
    } on Failure catch (failure) {
      if (emit.isDone || cardVersion != _cardVersion) return;
      emit(AttachmentFailureState(failure.message));
    } catch (_) {
      if (emit.isDone || cardVersion != _cardVersion) return;
      emit(
        const AttachmentFailureState(
          'Không thể xóa tệp đính kèm. Vui lòng thử lại sau.',
        ),
      );
    }
  }

  // Xử lý đặt ảnh làm ảnh bìa
  Future<void> _onSetAsCover(
    SetAsCoverEvent event,
    Emitter<AttachmentState> emit,
  ) async {
    _syncStateWithCard(event.cardId);
    final cardVersion = _cardVersion;
    _loadVersion++;
    emit(const AttachmentLoading());
    try {
      final result = await repository.setCoverUrl(
        cardId: event.cardId,
        coverUrl: event.coverUrl,
      );
      if (emit.isDone || cardVersion != _cardVersion) return;
      result.fold((failure) => emit(AttachmentFailureState(failure.message)), (
        _,
      ) {
        _currentCoverUrl = event.coverUrl;
        emit(AttachmentCoverUpdated(event.coverUrl));
      });
    } on Failure catch (failure) {
      if (emit.isDone || cardVersion != _cardVersion) return;
      emit(AttachmentFailureState(failure.message));
    } catch (_) {
      if (emit.isDone || cardVersion != _cardVersion) return;
      emit(const AttachmentFailureState('Không thể cập nhật ảnh bìa.'));
    }
  }

  // Xử lý gỡ ảnh bìa khỏi thẻ
  Future<void> _onRemoveCover(
    RemoveCoverEvent event,
    Emitter<AttachmentState> emit,
  ) async {
    _syncStateWithCard(event.cardId);
    final cardVersion = _cardVersion;
    _loadVersion++;
    emit(const AttachmentLoading());
    try {
      final result = await repository.removeCoverImage(
        cardId: event.cardId,
        coverPath: event.coverPath,
      );
      if (emit.isDone || cardVersion != _cardVersion) return;
      result.fold((failure) => emit(AttachmentFailureState(failure.message)), (
        _,
      ) {
        _currentCoverUrl = null;
        emit(const AttachmentCoverUpdated(''));
      });
    } on Failure catch (failure) {
      if (emit.isDone || cardVersion != _cardVersion) return;
      emit(AttachmentFailureState(failure.message));
    } catch (_) {
      if (emit.isDone || cardVersion != _cardVersion) return;
      emit(const AttachmentFailureState('Không thể gỡ ảnh bìa khỏi thẻ.'));
    }
  }
}
