import 'package:flutter/material.dart';

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

class AttachmentSourceSheet extends StatefulWidget {
  final ValueChanged<File> onPicked;
  const AttachmentSourceSheet({super.key, required this.onPicked});
  @override
  State<AttachmentSourceSheet> createState() => _AttachmentSourceSheetState();
}

class _AttachmentSourceSheetState extends State<AttachmentSourceSheet> {
  String? _error;

  @override
  Widget build(BuildContext context) {
    final modalCtx = context;
    final imagePicker = ImagePicker();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Mục 1: Chụp ảnh
            InkWell(
              onTap: () async {
                if (_error != null) setState(() => _error = null);
                try {
                  final picked = await imagePicker.pickImage(
                    source: ImageSource.camera,
                    imageQuality: 85,
                  );
                  if (picked == null) return;
                  final file = File(picked.path);
                  if (!context.mounted) return;
                  if (modalCtx.mounted) {
                    Navigator.of(modalCtx).pop();
                  }
                  widget.onPicked(file);
                } catch (_) {
                  if (!context.mounted) return;
                  setState(
                    () => _error = 'Không thể mở máy ảnh trên thiết bị.',
                  );
                }
              },
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                child: Row(
                  children: [
                    Icon(
                      Icons.camera_alt_outlined,
                      size: 22,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    SizedBox(width: 18),
                    Text(
                      'Chụp ảnh',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w400,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Mục 2: Tệp
            InkWell(
              onTap: () async {
                if (_error != null) setState(() => _error = null);
                try {
                  final files = await FilePicker.pickFiles();
                  if (files.isEmpty || files.first.path == null) {
                    return;
                  }
                  final file = File(files.first.path!);
                  if (!context.mounted) return;
                  if (modalCtx.mounted) {
                    Navigator.of(modalCtx).pop();
                  }
                  widget.onPicked(file);
                } catch (_) {
                  if (!context.mounted) return;
                  setState(
                    () => _error =
                        'Không thể mở trình quản lý tệp trên thiết bị.',
                  );
                }
              },
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                child: Row(
                  children: [
                    Icon(
                      Icons.attach_file_rounded,
                      size: 22,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    SizedBox(width: 18),
                    Text(
                      'Tệp',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w400,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_error case final message?)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
