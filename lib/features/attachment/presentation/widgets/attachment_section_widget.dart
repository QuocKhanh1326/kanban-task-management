import 'attachment_delete_dialog.dart';
import 'attachment_source_sheet.dart';
import 'attachment_document_row.dart';
import 'attachment_thumbnail.dart';
import 'attachment_image_tile.dart';
import 'attachment_section_body.dart';

import 'dart:io';

import '../attachment_media_cache.dart';

import 'package:flutter/material.dart';

import '../../../../core/widgets/app_snack_bar.dart';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/attachment_file_types.dart';
import '../../domain/entities/attachment.dart';
import '../bloc/attachment_bloc.dart';
import '../bloc/attachment_event.dart';
import '../bloc/attachment_state.dart';
import 'attachment_preview_dialog.dart';

// Widget hiển thị Khu vực Tệp đính kèm & Ảnh bìa trong Chi tiết Thẻ (AttachmentSectionWidget)
class AttachmentSectionWidget extends StatefulWidget {
  final String boardId;
  final String cardId;
  final String? coverUrl;
  final ValueChanged<String?> onCoverChanged;
  final ValueChanged<int>? onAttachmentCountChanged;
  final bool asSliver, readOnly;

  const AttachmentSectionWidget({
    super.key,
    required this.boardId,
    required this.cardId,
    this.coverUrl,
    required this.onCoverChanged,
    this.onAttachmentCountChanged,
    this.asSliver = false,
    this.readOnly = false,
  });

  @override
  State<AttachmentSectionWidget> createState() =>
      _AttachmentSectionWidgetState();
}

class _AttachmentSectionWidgetState extends State<AttachmentSectionWidget> {
  late final AttachmentMediaCache _media;
  Future<File?> _loadAttachmentFile(
    Attachment item, {
    bool notify = true,
  }) async {
    try {
      final result = await context
          .read<AttachmentBloc>()
          .repository
          .getAttachmentFile(item);
      if (!mounted) return null;
      return result.fold<File?>(
        (failure) {
          if (notify) {
            showAppSnackBar(context, failure.message);
          }
          return null;
        },
        (file) {
          _media.rememberFile(item.fileUrl, file);
          return file;
        },
      );
    } catch (_) {
      if (mounted && notify) {
        showAppSnackBar(
          context,
          'Không thể đọc nội dung tệp. Vui lòng thử lại.',
        );
      }
      return null;
    }
  }

  List<Attachment> _attachments = [];
  bool _isLoading = false;
  bool _isMutating = false;
  bool _isImagesExpanded = true;
  bool _isFilesExpanded = true;

  @override
  void initState() {
    super.initState();
    _media = AttachmentMediaCache.maybeOf(context) ?? AttachmentMediaCache();
  }

  File? _getLocalFileFor(Attachment item) =>
      _media.localFile(item.fileUrl, size: item.fileSize);

  void _startOptimisticUpload(File file) {
    int fileSize = 0;
    try {
      fileSize = file.lengthSync();
    } catch (_) {}

    if (fileSize > 0 && fileSize <= AttachmentBloc.maxAttachmentSizeBytes) {
      final fileName = file.path.split(RegExp(r'[/\\]')).last;
      final fileType = attachmentMimeType(fileName);
      _media.rememberFile(file.path, file);

      final optimisticItem = Attachment(
        id: 'temp_${DateTime.now().microsecondsSinceEpoch}',
        cardId: widget.cardId,
        uploadedBy: '',
        fileName: fileName,
        fileUrl: file.path,
        fileType: fileType,
        fileSize: fileSize,
        createdAt: DateTime.now(),
      );

      setState(() {
        _attachments = [
          ..._attachments.where((e) => !e.id.startsWith('temp_')),
          optimisticItem,
        ];
      });
    } else {
      _isMutating = true;
    }

    context.read<AttachmentBloc>().add(
      UploadAttachmentEvent(
        boardId: widget.boardId,
        cardId: widget.cardId,
        file: file,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AttachmentBloc, AttachmentState>(
      listenWhen: (previous, current) => previous != current,
      listener: (context, state) {
        if (state is AttachmentLoading) {
          setState(() {
            _isLoading = true;
          });
        } else {
          setState(() {
            _isLoading = false;
            _isMutating = false;
          });
        }

        if (state is AttachmentFailureState) {
          setState(() {
            _attachments = _attachments
                .where((e) => !e.id.startsWith('temp_'))
                .toList();
          });
          showAppSnackBar(context, state.message);
        } else if (state is AttachmentCoverUpdated) {
          widget.onCoverChanged(state.coverUrl.isEmpty ? null : state.coverUrl);
        } else if (state is AttachmentLoaded) {
          setState(() {
            _attachments = state.attachments;
          });
          widget.onAttachmentCountChanged?.call(state.attachments.length);
          if (state.coverUrl != null && state.coverUrl != widget.coverUrl) {
            widget.onCoverChanged(state.coverUrl);
          }
        }
      },
      builder: (context, state) {
        final isBusy =
            state is AttachmentLoading ||
            state is AttachmentProgress ||
            _isLoading;
        final currentAttachments = state is AttachmentLoaded
            ? state.attachments
            : _attachments;
        final showLoadingBar =
            isBusy && (currentAttachments.isEmpty || _isMutating);

        return AttachmentSectionBody(
          asSliver: widget.asSliver,
          currentAttachments: currentAttachments,
          showLoadingBar: showLoadingBar,
          imagesExpanded: _isImagesExpanded,
          filesExpanded: _isFilesExpanded,
          onAdd: widget.readOnly ? null : _showAttachmentBottomSheet,
          onToggleImages: () =>
              setState(() => _isImagesExpanded = !_isImagesExpanded),
          onToggleFiles: () =>
              setState(() => _isFilesExpanded = !_isFilesExpanded),
          imageBuilder: (item) => AttachmentImageTile(
            key: ValueKey(item.id),
            item: item,
            width: double.infinity,
            thumbnail: AttachmentThumbnail(
              item: item,
              localFile: _getLocalFileFor(item),
              load: () => _loadAttachmentFile(item, notify: false),
            ),
            onOpen: () => _openImagePreview(item),
            onCover: widget.readOnly ? null : () => _setAttachmentAsCover(item),
            onDownload: () => _downloadAttachment(item),
            onDelete: widget.readOnly
                ? null
                : () => _confirmDeleteAttachment(item),
          ),
          documentBuilder: (item) => AttachmentDocumentRow(
            item: item,
            onDownload: () => _downloadAttachment(item),
            onDelete: widget.readOnly
                ? null
                : () => _confirmDeleteAttachment(item),
          ),
        );
      },
    );
  }

  // Mở hộp thoại xem trước ảnh Pinch-to-zoom
  Future<void> _openImagePreview(Attachment item) async {
    final file = _getLocalFileFor(item) ?? await _loadAttachmentFile(item);
    if (file == null || !mounted) return;
    AttachmentPreviewDialog.show(
      context: context,
      imageUrl: item.fileUrl,
      fileName: item.fileName,
      localFile: file,
      onSetAsCover: widget.readOnly ? null : () => _setAttachmentAsCover(item),
      onDownload: () => _downloadAttachment(item),
    );
  }

  // Đặt tệp ảnh làm ảnh bìa theo thời hạn URL hiện hành.
  Future<void> _setAttachmentAsCover(Attachment item) async {
    final localFile = _getLocalFileFor(item);
    String coverUrl = _media.displayUrl(item.fileUrl);
    if (localFile != null) {
      _media.rememberFile(coverUrl, localFile);
      _media.rememberFile(item.fileUrl, localFile);
    }

    // Hiển thị ảnh bìa ngay lập tức trên giao diện (Optimistic UI)
    widget.onCoverChanged(coverUrl);

    // Sinh URL có thời hạn 10 năm theo hợp đồng hiện hành; URL vẫn có thể hết hạn hoặc bị thu hồi.
    try {
      final repo = context.read<AttachmentBloc>().repository;
      final result = await repo.getSignedUrl(
        item.fileUrl,
        expiresIn: 315360000,
      );
      final bool success = result.fold(
        (failure) {
          if (mounted) {
            showAppSnackBar(context, failure.message);
          }
          return false;
        },
        (longLivedSignedUrl) {
          if (longLivedSignedUrl.isNotEmpty) {
            _media.rememberUrl(item.fileUrl, longLivedSignedUrl);
            _media.rememberUrl(longLivedSignedUrl, longLivedSignedUrl);
            if (localFile != null) {
              _media.rememberFile(longLivedSignedUrl, localFile);
            }
            coverUrl = longLivedSignedUrl;
            widget.onCoverChanged(coverUrl);
            return true;
          }
          return false;
        },
      );
      if (!success &&
          (!coverUrl.startsWith('http://') &&
              !coverUrl.startsWith('https://'))) {
        return;
      }
    } catch (_) {}

    if (!mounted) return;
    context.read<AttachmentBloc>().add(
      SetAsCoverEvent(cardId: widget.cardId, coverUrl: coverUrl),
    );
  }

  // Tải tệp về máy thông qua Signed URL
  Future<void> _downloadAttachment(Attachment item) async {
    final file = _getLocalFileFor(item) ?? await _loadAttachmentFile(item);
    if (file == null || !mounted) return;
    var copiedLink = false;
    try {
      final result = await context
          .read<AttachmentBloc>()
          .repository
          .getSignedUrl(item.fileUrl);
      final url = result.rightOrNull;
      if (url != null && url.isNotEmpty) {
        await Clipboard.setData(ClipboardData(text: url));
        copiedLink = true;
      }
    } catch (_) {}
    if (!mounted) return;
    showAppSnackBar(
      context,
      copiedLink
          ? 'Đã lưu bản ngoại tuyến và sao chép liên kết tải.'
          : 'Đã lưu bản tệp để đọc ngoại tuyến.',
      kind: AppSnackBarKind.success,
    );
  }

  // Hộp thoại xác nhận xóa tệp đính kèm
  void _confirmDeleteAttachment(Attachment item) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AttachmentDeleteDialog(
        fileName: item.fileName,
        onConfirm: () {
          Navigator.of(ctx).pop();
          context.read<AttachmentBloc>().add(
            DeleteAttachmentEvent(
              attachmentId: item.id,
              storagePath: item.fileUrl,
              cardId: widget.cardId,
            ),
          );
        },
      ),
    );
  }

  // Mở Bottom Sheet phẳng theo mẫu bottom sheet mẫu.jpg (Chụp ảnh & Tệp)
  void _showAttachmentBottomSheet() {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => AttachmentSourceSheet(onPicked: _startOptimisticUpload),
    );
  }
}
