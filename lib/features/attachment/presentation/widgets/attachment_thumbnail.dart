import 'package:flutter/material.dart';

import '../../domain/entities/attachment.dart';

import 'dart:io';

class AttachmentThumbnail extends StatefulWidget {
  final Attachment item;
  final File? localFile;
  final Future<File?> Function() load;
  const AttachmentThumbnail({
    super.key,
    required this.item,
    required this.localFile,
    required this.load,
  });
  @override
  State<AttachmentThumbnail> createState() => _AttachmentThumbnailState();
}

class _AttachmentThumbnailState extends State<AttachmentThumbnail> {
  Future<File?>? _loading;
  @override
  void initState() {
    super.initState();
    if (widget.localFile == null) _loading = widget.load();
  }

  @override
  void didUpdateWidget(covariant AttachmentThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget.item.fileUrl != widget.item.fileUrl ||
        oldWidget.item.fileSize != widget.item.fileSize) {
      _loading = widget.localFile == null ? widget.load() : null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final localFile = widget.localFile;
    if (localFile != null) {
      return Image.file(
        localFile,
        fit: BoxFit.cover,
        cacheWidth: 360,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _buildImagePlaceholder(),
      );
    }

    return FutureBuilder<File?>(
      future: _loading,
      builder: (context, snapshot) {
        final file = snapshot.data;
        if (file == null) return _buildImagePlaceholder();
        return Image.file(
          file,
          fit: BoxFit.cover,
          cacheWidth: 360,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => _buildImagePlaceholder(),
        );
      },
    );
  }

  Widget _buildImagePlaceholder() {
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      alignment: Alignment.center,
      child: const Icon(
        Icons.image_rounded,
        size: 36,
        color: Color(0xFF8B5CF6),
      ),
    );
  }
}
