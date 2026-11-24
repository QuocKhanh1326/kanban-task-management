import 'package:flutter/material.dart';

import '../../domain/entities/attachment.dart';

import 'package:intl/intl.dart';

class AttachmentDocumentRow extends StatelessWidget {
  final Attachment item;
  final VoidCallback onDownload;
  final VoidCallback? onDelete;
  const AttachmentDocumentRow({
    super.key,
    required this.item,
    required this.onDownload,
    required this.onDelete,
  });
  @override
  Widget build(BuildContext context) {
    final formattedDate = DateFormat('dd/MM/yyyy HH:mm').format(item.createdAt);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: 1,
        ),
      ),
      child: Row(
        children: [
          _buildMimeTypeBadge(context, item),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.fileName,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Text(
                      item.formattedSize,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      ', ',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        formattedDate,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Tùy chọn tệp đính kèm',
            icon: Icon(
              Icons.more_vert_rounded,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              size: 20,
            ),

            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onSelected: (value) {
              if (value == 'download') {
                onDownload();
              } else if (value == 'delete') {
                onDelete?.call();
              }
            },
            itemBuilder: (context) => [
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
                      Text('Tải tệp xuống', style: TextStyle(fontSize: 13)),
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
    );
  }

  // Huy hiệu icon màu phân loại theo định dạng tệp
  Widget _buildMimeTypeBadge(BuildContext context, Attachment item) {
    Color badgeColor;
    IconData badgeIcon;

    if (item.isPdf) {
      badgeColor = Theme.of(context).colorScheme.error; // Đỏ cho PDF
      badgeIcon = Icons.picture_as_pdf_rounded;
    } else if (item.isImage) {
      badgeColor = const Color(0xFF8B5CF6); // Tím cho Hình ảnh
      badgeIcon = Icons.image_rounded;
    } else if (item.isDocument) {
      badgeColor = const Color(0xFF3B82F6); // Xanh dương cho Tài liệu
      badgeIcon = Icons.description_rounded;
    } else {
      badgeColor = Theme.of(context)
          .colorScheme
          .onSurfaceVariant; // Mặc định icon ghim kẹp giấy
      badgeIcon = Icons.attach_file_rounded;
    }

    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: badgeColor.withAlpha(28),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(child: Icon(badgeIcon, size: 20, color: badgeColor)),
    );
  }
}
