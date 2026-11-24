import '../../../../core/widgets/account_image_provider.dart';

import 'dart:io';

import 'package:flutter/material.dart';

// Hộp thoại xem trước ảnh phóng to thu nhỏ (Pinch-to-zoom Image Preview)
class AttachmentPreviewDialog extends StatelessWidget {
  final String imageUrl;
  final String fileName;
  final File? localFile;
  final VoidCallback? onSetAsCover;
  final VoidCallback? onDownload;

  const AttachmentPreviewDialog({
    super.key,
    required this.imageUrl,
    required this.fileName,
    this.localFile,
    this.onSetAsCover,
    this.onDownload,
  });

  // Hàm tiện ích hiển thị hộp thoại xem trước toàn màn hình
  static Future<void> show({
    required BuildContext context,
    required String imageUrl,
    required String fileName,
    File? localFile,
    VoidCallback? onSetAsCover,
    VoidCallback? onDownload,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withAlpha(220),
      builder: (ctx) => AttachmentPreviewDialog(
        imageUrl: imageUrl,
        fileName: fileName,
        localFile: localFile,
        onSetAsCover: onSetAsCover,
        onDownload: onDownload,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
            width: 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Thanh tiêu đề và các nút thao tác
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              color: Theme.of(context).colorScheme.surface,
              child: Row(
                children: [
                  Icon(
                    Icons.image_rounded,
                    color: Theme.of(context).colorScheme.primary,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      fileName,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (onSetAsCover != null)
                    Tooltip(
                      message: 'Đặt làm ảnh bìa',
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: IconButton(
                          icon: Icon(
                            Icons.wallpaper_rounded,
                            color: Theme.of(context).colorScheme.primary,
                            size: 20,
                          ),
                          onPressed: () {
                            Navigator.of(context).pop();
                            onSetAsCover!();
                          },
                        ),
                      ),
                    ),
                  if (onDownload != null)
                    Tooltip(
                      message: 'Tải về máy',
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: IconButton(
                          icon: Icon(
                            Icons.download_rounded,
                            color: Theme.of(context).colorScheme.onSurface,
                            size: 20,
                          ),
                          onPressed: () {
                            onDownload!();
                          },
                        ),
                      ),
                    ),
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        size: 22,
                      ),
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ],
              ),
            ),

            // Khu vực phóng to thu nhỏ ảnh bằng InteractiveViewer
            Flexible(
              child: Container(
                constraints: const BoxConstraints(
                  minHeight: 240,
                  maxHeight: 520,
                ),
                color: Colors.black,
                alignment: Alignment.center,
                child: InteractiveViewer(
                  panEnabled: true,
                  boundaryMargin: const EdgeInsets.all(24),
                  minScale: 0.5,
                  maxScale: 4.0,
                  child: (localFile != null && localFile!.existsSync())
                      ? Image.file(localFile!, fit: BoxFit.contain)
                      : Image(
                          image: AccountImageProvider.of(context, imageUrl),
                          fit: BoxFit.contain,
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) return child;
                            final totalBytes =
                                loadingProgress.expectedTotalBytes;
                            final loadedBytes =
                                loadingProgress.cumulativeBytesLoaded;
                            final progress =
                                (totalBytes != null && totalBytes > 0)
                                ? loadedBytes / totalBytes
                                : null;
                            return Center(
                              child: SizedBox(
                                width: 32,
                                height: 32,
                                child: CircularProgressIndicator(
                                  value: progress,
                                  strokeWidth: 2.5,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Theme.of(context).colorScheme.primary,
                                  ),
                                ),
                              ),
                            );
                          },
                          errorBuilder: (context, error, stackTrace) => Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.broken_image_rounded,
                                  size: 48,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                                SizedBox(height: 12),
                                Text(
                                  'Không thể tải ảnh xem trước',
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
              ),
            ),

            // Gợi ý cử chỉ Pinch-to-zoom phía dưới
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: Theme.of(context).colorScheme.surface,
              alignment: Alignment.center,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.pinch_rounded,
                    size: 16,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Chụm hoặc vuốt hai ngón tay để phóng to / thu nhỏ ảnh',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
