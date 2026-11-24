import 'package:flutter/material.dart';

import '../../domain/entities/attachment.dart';
import 'attachment_image_tile.dart';

class AttachmentSectionBody extends StatelessWidget {
  final bool asSliver;
  final List<Attachment> currentAttachments;
  final bool showLoadingBar, imagesExpanded, filesExpanded;
  final VoidCallback? onAdd;
  final VoidCallback onToggleImages, onToggleFiles;
  final Widget Function(Attachment) imageBuilder;
  final Widget Function(Attachment) documentBuilder;
  const AttachmentSectionBody({
    super.key,
    required this.asSliver,
    required this.currentAttachments,
    required this.showLoadingBar,
    required this.imagesExpanded,
    required this.filesExpanded,
    required this.onAdd,
    required this.onToggleImages,
    required this.onToggleFiles,
    required this.imageBuilder,
    required this.documentBuilder,
  });
  @override
  Widget build(BuildContext context) {
    final imageAttachments = currentAttachments
        .where((e) => e.isImage)
        .toList();
    final fileAttachments = currentAttachments
        .where((e) => !e.isImage)
        .toList();
    final slivers = <Widget>[
      SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Tiêu đề khu vực Tệp đính kèm kèm nút dấu + bên phải mở Bottom Sheet
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.attach_file_rounded,
                      size: 16,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'TỆP ĐÍNH KÈM (${currentAttachments.length})',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
                if (onAdd != null)
                  Tooltip(
                    message: 'Thêm tệp đính kèm',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: onAdd,
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                            width: 1,
                          ),
                        ),
                        child: Icon(
                          Icons.add_rounded,
                          size: 18,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),

            // Thanh tiến độ tải lên tệp
            if (showLoadingBar) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  minHeight: 4,
                  backgroundColor: Theme.of(context)
                      .colorScheme
                      .surfaceContainerHigh,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Đang xử lý tệp... Vui lòng đợi trong giây lát.',
                style: TextStyle(
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
            ],

            if (imageAttachments.isNotEmpty) ...[
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  onToggleImages();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        Icons.image_outlined,
                        size: 20,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Tệp đính kèm hình ảnh',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                      Icon(
                        imagesExpanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 22,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
              if (imagesExpanded) const SizedBox(height: 4),
            ],
          ],
        ),
      ),
      if (imageAttachments.isNotEmpty && imagesExpanded)
        SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisExtent: AttachmentImageTile.height,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
          ),
          itemCount: imageAttachments.length,
          itemBuilder: (context, index) =>
              imageBuilder(imageAttachments[index]),
          findChildIndexCallback: (key) {
            final index = imageAttachments.indexWhere(
              (item) => ValueKey(item.id) == key,
            );
            return index < 0 ? null : index;
          },
        ),
      if (fileAttachments.isNotEmpty)
        SliverToBoxAdapter(
          child: Column(
            children: [
              if (imageAttachments.isNotEmpty && imagesExpanded)
                const SizedBox(height: 10),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  onToggleFiles();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        Icons.description_outlined,
                        size: 20,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Các tệp đính kèm',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                      Icon(
                        filesExpanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 22,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
              if (filesExpanded) ...[
                const SizedBox(height: 4),
                Column(
                  children: [
                    for (int i = 0; i < fileAttachments.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      documentBuilder(fileAttachments[i]),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
    ];
    return asSliver
        ? SliverMainAxisGroup(slivers: slivers)
        : CustomScrollView(slivers: slivers);
  }
}
