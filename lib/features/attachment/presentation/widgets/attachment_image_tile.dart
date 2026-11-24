import 'package:flutter/material.dart';

import '../../domain/entities/attachment.dart';

class AttachmentImageTile extends StatelessWidget {
  static const double height = 125;
  final Attachment item;
  final double width;
  final Widget thumbnail;
  final VoidCallback onOpen, onDownload;
  final VoidCallback? onCover, onDelete;
  const AttachmentImageTile({
    super.key,
    required this.item,
    required this.width,
    required this.thumbnail,
    required this.onOpen,
    required this.onCover,
    required this.onDownload,
    required this.onDelete,
  });
  @override
  Widget build(BuildContext context) {
    final isUploadingOptimistic = item.id.startsWith('temp_');
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(onTap: () => onOpen(), child: thumbnail),
          if (isUploadingOptimistic)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(
                minHeight: 2,
                backgroundColor: Colors.transparent,
                valueColor: AlwaysStoppedAnimation<Color>(
                  Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          // Lớp phủ mờ ở đáy ảnh kèm tên, dung lượng và nút 3 chấm dọc
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.only(
                left: 8,
                right: 2,
                top: 14,
                bottom: 4,
              ),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black.withAlpha(185)],
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          item.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          item.formattedSize,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Tùy chọn tệp đính kèm',
                    padding: EdgeInsets.zero,
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      color: Colors.white,
                      size: 20,
                    ),

                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    onSelected: (value) {
                      if (value == 'cover') {
                        onCover?.call();
                      } else if (value == 'download') {
                        onDownload();
                      } else if (value == 'delete') {
                        onDelete?.call();
                      }
                    },
                    itemBuilder: (context) => [
                      if (onCover != null)
                        PopupMenuItem<String>(
                          value: 'cover',
                          child: Builder(
                            builder: (context) => Row(
                              children: [
                                Icon(
                                  Icons.wallpaper_rounded,
                                  size: 18,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                SizedBox(width: 10),
                                Text(
                                  'Đặt làm ảnh bìa',
                                  style: TextStyle(fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                        ),
                      PopupMenuItem<String>(
                        value: 'download',
                        child: Builder(
                          builder: (context) => Row(
                            children: [
                              Icon(
                                Icons.download_rounded,
                                size: 18,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                              SizedBox(width: 10),
                              Text(
                                'Tải tệp xuống',
                                style: TextStyle(fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (onDelete != null)
                        PopupMenuItem<String>(
                          value: 'delete',
                          child: Builder(
                            builder: (context) => Row(
                              children: [
                                Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: Theme.of(context).colorScheme.error,
                                ),
                                SizedBox(width: 10),
                                Text(
                                  'Xóa tệp',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
