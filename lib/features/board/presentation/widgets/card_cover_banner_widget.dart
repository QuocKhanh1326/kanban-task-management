import '../../../../core/widgets/account_image_provider.dart';
import '../../../attachment/domain/repositories/cover_url_resolver.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../attachment/presentation/attachment_media_cache.dart';

// Widget hiển thị ảnh bìa thông minh: tự động làm mới Signed URL khi hết hạn
class CardCoverBannerWidget extends StatefulWidget {
  final String coverUrl;
  final File? localCoverFile;
  final double height;
  final int? cacheWidth;
  final VoidCallback? onTap;
  final BorderRadius? borderRadius;

  const CardCoverBannerWidget({
    super.key,
    required this.coverUrl,
    this.localCoverFile,
    this.height = 200,
    this.cacheWidth,
    this.onTap,
    this.borderRadius,
  });

  @override
  State<CardCoverBannerWidget> createState() => _CardCoverBannerWidgetState();
}

class _CardCoverBannerWidgetState extends State<CardCoverBannerWidget> {
  late String _activeUrl;
  bool _isRefreshing = false;
  bool _hasFailed = false;

  @override
  void initState() {
    super.initState();
    _activeUrl =
        (AttachmentMediaCache.maybeOf(context)?.displayUrl(widget.coverUrl) ??
        widget.coverUrl);
    _checkAndRefreshExpiredUrl();
  }

  @override
  void didUpdateWidget(covariant CardCoverBannerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.coverUrl != widget.coverUrl) {
      _activeUrl =
          (AttachmentMediaCache.maybeOf(context)?.displayUrl(widget.coverUrl) ??
          widget.coverUrl);
      _hasFailed = false;
      _checkAndRefreshExpiredUrl();
    }
  }

  // Tự động kiểm tra và làm mới token của Signed URL nếu đã hết hạn
  void _checkAndRefreshExpiredUrl() {
    if (widget.localCoverFile != null) return;
    if (_isTokenExpired(_activeUrl)) {
      _refreshSignedUrl();
    }
  }

  // Tiện ích kiểm tra xem token JWT của Signed URL đã hết hạn hay chưa
  static bool _isTokenExpired(String url) {
    try {
      final uri = Uri.tryParse(url);
      final token = uri?.queryParameters['token'];
      if (token == null || token.isEmpty) return false;

      final parts = token.split('.');
      if (parts.length < 2) return false;

      final payload = utf8.decode(
        base64Url.decode(base64Url.normalize(parts[1])),
      );
      final map = jsonDecode(payload);
      final exp = map['exp'];
      if (exp is int) {
        final expDate = DateTime.fromMillisecondsSinceEpoch(exp * 1000);
        return DateTime.now().isAfter(expDate);
      }
    } catch (_) {}
    return false;
  }

  // Yêu cầu Supabase cấp Signed URL dài hạn mới cho tệp ảnh bìa
  Future<void> _refreshSignedUrl() async {
    if (_isRefreshing) return;
    _isRefreshing = true;

    final source = widget.coverUrl;
    try {
      final resolvedUrl = await context.read<CoverUrlResolver>()(source);
      if (mounted &&
          widget.coverUrl == source &&
          resolvedUrl != null &&
          resolvedUrl.isNotEmpty) {
        AttachmentMediaCache.maybeOf(context)?.rememberUrl(source, resolvedUrl);
        setState(() {
          _activeUrl = resolvedUrl;
          _hasFailed = false;
        });
      }
    } catch (_) {
      if (mounted && widget.coverUrl == source) {
        setState(() => _hasFailed = true);
      }
    } finally {
      _isRefreshing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ImageFrameBuilder? thumbnailFrameBuilder = widget.cacheWidth == null
        ? null
        : (context, child, frame, wasSynchronouslyLoaded) {
            if (wasSynchronouslyLoaded) return child;
            return ColoredBox(
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              child: AnimatedOpacity(
                opacity: frame == null ? 0 : 1,
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 120),
                child: child,
              ),
            );
          };
    final image = ResizeImage.resizeIfNeeded(
      widget.cacheWidth,
      null,
      AccountImageProvider.of(
        context,
        widget.localCoverFile == null ? _activeUrl : widget.coverUrl,
        localFile: widget.localCoverFile,
      ),
    );
    Widget content;

    if (widget.localCoverFile != null) {
      content = Image(
        image: image,
        height: widget.height,
        width: double.infinity,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        frameBuilder: thumbnailFrameBuilder,
      );
    } else if (_hasFailed && !_activeUrl.startsWith('http')) {
      content = Container(
        height: widget.height > 100 ? 80 : widget.height,
        color: Theme.of(context).colorScheme.surface,
        alignment: Alignment.center,
        child: Text(
          'Không thể tải ảnh bìa',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 12,
          ),
        ),
      );
    } else {
      content = Image(
        image: image,
        height: widget.height,
        width: double.infinity,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        frameBuilder: thumbnailFrameBuilder,
        loadingBuilder: thumbnailFrameBuilder != null
            ? null
            : (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                return Container(
                  height: widget.height,
                  width: double.infinity,
                  color: Theme.of(context).colorScheme.surfaceContainerHigh,
                  alignment: Alignment.center,
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                );
              },
        errorBuilder: (context, error, stackTrace) {
          // Khi phát sinh lỗi tải ảnh (như token hết hạn), kích hoạt làm mới tự động
          if (!_isRefreshing && !_hasFailed) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _refreshSignedUrl();
            });
          }
          return Container(
            height: widget.height > 100 ? 80 : widget.height,
            color: Theme.of(context).colorScheme.surface,
            alignment: Alignment.center,
            child: Text(
              'Không thể tải ảnh bìa',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
          );
        },
      );
    }

    if (widget.borderRadius != null) {
      content = ClipRRect(borderRadius: widget.borderRadius!, child: content);
    }

    if (widget.onTap != null) {
      return GestureDetector(onTap: widget.onTap, child: content);
    }

    return content;
  }
}
