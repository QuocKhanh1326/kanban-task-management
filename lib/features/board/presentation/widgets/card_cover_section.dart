import 'package:flutter/material.dart';

import '../../../attachment/presentation/attachment_media_cache.dart';
import '../../../attachment/presentation/widgets/attachment_preview_dialog.dart';
import 'card_cover_banner_widget.dart';

class CardCoverSection extends StatelessWidget {
  final String coverUrl;
  final VoidCallback? onRemove;
  const CardCoverSection({
    super.key,
    required this.coverUrl,
    required this.onRemove,
  });
  @override
  Widget build(BuildContext context) => Builder(
    builder: (context) {
      final localCoverFile = AttachmentMediaCache.maybeOf(context)
          ?.localFile(coverUrl);
      final displayCoverUrl =
          (AttachmentMediaCache.maybeOf(context)?.displayUrl(coverUrl) ??
          coverUrl);
      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
            width: 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            CardCoverBannerWidget(
              coverUrl: coverUrl,
              localCoverFile: localCoverFile,
              height: 200,
              onTap: () {
                AttachmentPreviewDialog.show(
                  context: context,
                  imageUrl: displayCoverUrl,
                  fileName: 'Ảnh bìa thẻ',
                  localFile: localCoverFile,
                );
              },
            ),
            if (onRemove != null)
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.black.withAlpha(160),
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: Color(0xFFFB7185),
                      size: 20,
                    ),
                    tooltip: 'Gỡ ảnh bìa',
                    onPressed: onRemove,
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
