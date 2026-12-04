import 'package:flutter/foundation.dart';

import '../../domain/entities/attachment.dart';

@immutable
abstract class AttachmentState {
  const AttachmentState();
}

class AttachmentInitial extends AttachmentState {
  const AttachmentInitial();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is AttachmentInitial;

  @override
  int get hashCode => runtimeType.hashCode;
}

class AttachmentLoading extends AttachmentState {
  const AttachmentLoading();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is AttachmentLoading;

  @override
  int get hashCode => runtimeType.hashCode;
}

class AttachmentProgress extends AttachmentState {
  final double progress;

  const AttachmentProgress(this.progress);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AttachmentProgress && other.progress == progress;
  }

  @override
  int get hashCode => progress.hashCode;
}

class AttachmentLoaded extends AttachmentState {
  final List<Attachment> attachments;
  final String? coverUrl;

  const AttachmentLoaded(this.attachments, {this.coverUrl});

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AttachmentLoaded &&
        listEquals(other.attachments, attachments) &&
        other.coverUrl == coverUrl;
  }

  @override
  int get hashCode => Object.hash(Object.hashAll(attachments), coverUrl);
}

class AttachmentCoverUpdated extends AttachmentState {
  final String coverUrl;

  const AttachmentCoverUpdated(this.coverUrl);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AttachmentCoverUpdated && other.coverUrl == coverUrl;
  }

  @override
  int get hashCode => coverUrl.hashCode;
}

class AttachmentFailureState extends AttachmentState {
  final String message;

  const AttachmentFailureState(this.message);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AttachmentFailureState && other.message == message;
  }

  @override
  int get hashCode => message.hashCode;
}
