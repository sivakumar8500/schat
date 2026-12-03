import 'dart:io';
import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:schat/utils/common_fontstyles.dart';
import 'package:schat/utils/common_icons.dart';
import 'package:schat/utils/common_spaces.dart';
import 'package:schat/utils/platform_view_helper/platform_view_helper.dart';
import 'package:audioplayers/audioplayers.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:dio/dio.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:schat/core/security/secure_attachment_service.dart';
import 'package:schat/features/chat_screen/src/presentation/widgets/media_protection_bottom_sheet.dart';
import 'package:schat/core/storage/storage_service.dart';
import 'package:schat/common/widgets/upgrade_plan_bottom_sheet.dart';
import 'package:schat/features/chat_screen/src/presentation/widgets/view_once_icon_widget.dart';
import 'package:schat/features/chat_screen/src/presentation/widgets/in_app_word_viewer.dart';
import 'package:schat/features/chat_screen/src/presentation/widgets/in_app_excel_viewer.dart';
import 'package:schat/features/chat_screen/src/domain/repositories/chat_repository.dart';
import 'package:schat/features/chat_socket_screen/src/domain/chat_socket_repository.dart';
import 'package:schat/injection.dart';

class InAppViewer extends StatefulWidget {
  final String url;
  final String fileName;
  final String type; // 'image', 'video', 'audio', 'file'
  final String? mediaId;
  final bool allowShare;
  final bool allowDownload;
  final bool isViewOnce;
  final bool isMe;
  final bool isForwarded;
  final bool isReadOnly;
  final VoidCallback? onSharePressed;
  final VoidCallback? onDownloadPressed;
  final VoidCallback? onViewed;

  const InAppViewer({
    super.key,
    required this.url,
    required this.fileName,
    required this.type,
    this.mediaId,
    this.allowShare = true,
    this.allowDownload = true,
    this.isViewOnce = false,
    this.isMe = false,
    this.isForwarded = false,
    this.isReadOnly = false,
    this.onSharePressed,
    this.onDownloadPressed,
    this.onViewed,
  });

  static void show(
    BuildContext context, {
    required String url,
    required String fileName,
    required String type,
    String? mediaId,
    bool allowShare = true,
    bool allowDownload = true,
    bool isViewOnce = false,
    bool isMe = false,
    bool isForwarded = false,
    bool isReadOnly = false,
    VoidCallback? onSharePressed,
    VoidCallback? onDownloadPressed,
    VoidCallback? onViewed,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => InAppViewer(
          url: url,
          fileName: fileName,
          type: type,
          mediaId: mediaId,
          allowShare: allowShare,
          allowDownload: allowDownload,
          isViewOnce: isViewOnce,
          isMe: isMe,
          isForwarded: isForwarded,
          isReadOnly: isReadOnly,
          onSharePressed: onSharePressed,
          onDownloadPressed: onDownloadPressed,
          onViewed: onViewed,
        ),
      ),
    );
  }

  @override
  State<InAppViewer> createState() => _InAppViewerState();
}

class _InAppViewerState extends State<InAppViewer> with SingleTickerProviderStateMixin {
  File? _decryptedTempFile;
  File? _tempFileToCleanup;
  bool _isLoading = true;
  String? _errorMessage;
  String? _effectiveMediaId;
  StreamSubscription? _socketSub;
  bool _isViewRestricted = false;

  final TransformationController _transformationController = TransformationController();
  late AnimationController _animationController;
  Animation<Matrix4>? _zoomAnimation;
  double _currentScale = 1.0;
  Offset? _doubleTapPosition;

  @override
  void initState() {
    super.initState();
    _effectiveMediaId = widget.mediaId;
    if (_effectiveMediaId == null || _effectiveMediaId!.isEmpty) {
      _effectiveMediaId = SecureAttachmentService.findMediaId(widget.url) ??
          SecureAttachmentService.findMediaId(widget.fileName);
    }
    _listenToPermissionUpdates();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    )..addListener(() {
        if (_zoomAnimation != null) {
          _transformationController.value = _zoomAnimation!.value;
        }
      });
    _transformationController.addListener(_onTransformationChanged);
    _prepareAttachment();
    if (widget.onViewed != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.onViewed!();
        }
      });
    }
  }

  void _listenToPermissionUpdates() {
    try {
      _socketSub = getIt<ChatSocketRepository>().onMessage.listen((data) {
        final type = data['type']?.toString();
        if (type == 'file_permission_revoked' || type == 'file_permission_updated' || type == 'media_access_revoked') {
          final fileId = (data['file_id'] ?? data['fileId'] ?? data['media_id'] ?? data['mediaId'])?.toString();
          if (fileId != null && _effectiveMediaId != null && (fileId == _effectiveMediaId || _effectiveMediaId!.contains(fileId))) {
            final isRevoked = type == 'file_permission_revoked' || type == 'media_access_revoked';
            final perms = data['permissions'];
            final canView = isRevoked ? false : (perms is Map ? (perms['can_view'] ?? perms['canView']) : null);
            if (canView == false) {
              if (mounted) {
                setState(() {
                  _isViewRestricted = true;
                });
              }
            }
          }
        }
      });
    } catch (_) {}
  }

  void _onTransformationChanged() {
    final scale = _transformationController.value.getMaxScaleOnAxis();
    if ((scale - _currentScale).abs() > 0.04) {
      if (mounted) {
        setState(() {
          _currentScale = scale;
        });
      }
    }
  }

  void _animateToMatrix(Matrix4 targetMatrix) {
    _zoomAnimation = Matrix4Tween(
      begin: _transformationController.value,
      end: targetMatrix,
    ).animate(CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic));
    _animationController.forward(from: 0);
  }

  void _zoomIn() {
    final double targetScale = (_currentScale * 1.5).clamp(1.0, 8.0);
    _zoomToScale(targetScale);
  }

  void _zoomOut() {
    final double targetScale = (_currentScale / 1.5).clamp(1.0, 8.0);
    _zoomToScale(targetScale);
  }

  void _resetZoom() {
    _animateToMatrix(Matrix4.identity());
  }

  void _zoomToScale(double targetScale) {
    final Matrix4 target = Matrix4.diagonal3Values(targetScale, targetScale, 1.0);
    _animateToMatrix(target);
  }

  void _handleDoubleTapDown(TapDownDetails details) {
    _doubleTapPosition = details.localPosition;
  }

  void _handleDoubleTap() {
    if (_currentScale > 1.25) {
      _resetZoom();
    } else {
      final position = _doubleTapPosition ?? Offset.zero;
      const targetScale = 2.5;
      final x = -position.dx * (targetScale - 1);
      final y = -position.dy * (targetScale - 1);
      final Matrix4 target = Matrix4.identity()
        ..setTranslationRaw(x, y, 0.0)
        ..scaleByDouble(targetScale, targetScale, 1.0, 1.0);
      _animateToMatrix(target);
    }
  }

  Future<void> _prepareAttachment() async {
    try {
      if (kIsWeb) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      var resolvedUrl = SecureAttachmentService.resolveFullUrl(widget.url);
      final rawPath = widget.url.replaceAll('file://', '').trim();

      String targetLocalPath = '';
      if (!kIsWeb && resolvedUrl.isNotEmpty && File(resolvedUrl).existsSync()) {
        targetLocalPath = resolvedUrl;
      } else if (!kIsWeb && rawPath.isNotEmpty && File(rawPath).existsSync()) {
        targetLocalPath = rawPath;
      }

      if (targetLocalPath.isEmpty && !kIsWeb) {
        final recovered = SecureAttachmentService.findLocalFile(
          pathOrKey: widget.url,
          fileName: widget.fileName,
        );
        if (recovered != null && File(recovered).existsSync()) {
          targetLocalPath = recovered;
        }
      }

      if (targetLocalPath.isNotEmpty) {
        // If local file is encrypted with .enc or has encrypted bytes, decrypt it to temporary file first
        final bool isEnc = targetLocalPath.toLowerCase().endsWith('.enc') ||
            widget.fileName.toLowerCase().endsWith('.enc') ||
            SecureAttachmentService.isFileEncryptedSync(targetLocalPath);
        if (isEnc) {
          var cleanName = widget.fileName;
          while (cleanName.toLowerCase().endsWith('.enc')) {
            cleanName = cleanName.substring(0, cleanName.length - 4);
          }
          if (cleanName.isEmpty) cleanName = 'attachment';
          try {
            final tempFile = await getIt<SecureAttachmentService>().decryptToTemporaryFile(
              encryptedFilePath: targetLocalPath,
              originalFileName: cleanName,
            );
            if (mounted) {
              setState(() {
                _decryptedTempFile = tempFile;
                _tempFileToCleanup = tempFile;
                _isLoading = false;
              });
            }
            return;
          } catch (decErr) {
            debugPrint('InAppViewer: Local encrypted file failed to decrypt ($decErr), purging corrupt file and falling back to server view URL');
            try {
              final badFile = File(targetLocalPath);
              if (badFile.existsSync()) await badFile.delete();
            } catch (_) {}
            // Fall through to remote URL download below
          }
        } else {
          if (mounted) {
            setState(() {
              _decryptedTempFile = File(targetLocalPath);
              _tempFileToCleanup = null; // Do NOT clean up permanent local files!
              _isLoading = false;
            });
          }
          return;
        }
      }

      // If local file does not exist, and resolvedUrl is empty or dead local path or raw S3 URL,
      // attempt to fetch presigned view URL from server using mediaId
      String? effectiveMediaId;
      if (widget.mediaId?.isNotEmpty == true && !widget.mediaId!.startsWith('temp_')) {
        effectiveMediaId = widget.mediaId;
      }
      effectiveMediaId ??= SecureAttachmentService.findMediaId(widget.url) ??
          SecureAttachmentService.findMediaId(widget.fileName);
      if (effectiveMediaId == null && widget.mediaId != null && RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(widget.mediaId!)) {
        effectiveMediaId = widget.mediaId;
      }
      _effectiveMediaId = effectiveMediaId;

      final bool isRawUnsignedS3 = (resolvedUrl.contains('amazonaws.com') ||
              resolvedUrl.contains(':9000') ||
              resolvedUrl.contains('/qlyncs-doc/')) &&
          !resolvedUrl.contains('X-Amz-Signature') &&
          !resolvedUrl.contains('X-Amz-Credential');

      final bool isHttpUrl = resolvedUrl.startsWith('http://') || resolvedUrl.startsWith('https://');
      if ((!isHttpUrl || isRawUnsignedS3) &&
          effectiveMediaId != null &&
          effectiveMediaId.isNotEmpty &&
          !effectiveMediaId.startsWith('temp_')) {
        try {
          final serverViewUrl = await getIt<ChatRepository>().getMediaViewUrl(effectiveMediaId);
          if (serverViewUrl != null && serverViewUrl.isNotEmpty) {
            resolvedUrl = SecureAttachmentService.resolveFullUrl(serverViewUrl);
          }
        } catch (e) {
          debugPrint('InAppViewer: Failed to fetch view URL for mediaId $effectiveMediaId: $e');
        }
      }

      if (!resolvedUrl.startsWith('http://') && !resolvedUrl.startsWith('https://')) {
        throw Exception('Attachment file is no longer available locally or on the server');
      }

      // 2. Fetch and decrypt securely from remote URL
      final secureService = getIt<SecureAttachmentService>();
      File? tempFile;
      try {
        tempFile = await secureService.getDecryptedTempFileForViewing(
          url: resolvedUrl,
          fileName: widget.fileName,
        );
      } catch (err) {
        if (effectiveMediaId != null && effectiveMediaId.isNotEmpty && !isRawUnsignedS3) {
          try {
            final serverViewUrl = await getIt<ChatRepository>().getMediaViewUrl(effectiveMediaId);
            if (serverViewUrl != null && serverViewUrl.isNotEmpty) {
              final newUrl = SecureAttachmentService.resolveFullUrl(serverViewUrl);
              tempFile = await secureService.getDecryptedTempFileForViewing(
                url: newUrl,
                fileName: widget.fileName,
              );
            }
          } catch (_) {}
        }
        if (tempFile == null) rethrow;
      }

      if (mounted) {
        setState(() {
          _decryptedTempFile = tempFile;
          _tempFileToCleanup = tempFile;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('InAppViewer preparation error: $e');
      if (mounted) {
        setState(() {
          if (widget.url.isEmpty || widget.url.startsWith('/') || widget.url.startsWith('file://')) {
            _errorMessage = 'Failed to load media: file is no longer available on this device';
          } else {
            _errorMessage = null; // Fallback to direct URL if valid HTTP
          }
          _isLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _socketSub?.cancel();
    _animationController.dispose();
    _transformationController.removeListener(_onTransformationChanged);
    _transformationController.dispose();
    if (_tempFileToCleanup != null) {
      getIt<SecureAttachmentService>().cleanupTempFile(_tempFileToCleanup);
    }
    super.dispose();
  }

  Widget _buildZoomControls() {
    final percent = (_currentScale * 100).round();
    const accentGreen = Color(0xFF00D084);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white24, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Zoom out button
          IconButton(
            icon: const Icon(Icons.remove_circle_outline, color: Colors.white, size: 22),
            tooltip: 'Zoom Out',
            padding: const EdgeInsets.all(4),
            constraints: const BoxConstraints(),
            onPressed: _currentScale > 1.05 ? _zoomOut : null,
          ),
          const SizedBox(width: 8),
          // Scale percentage indicator & tap to reset
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: _resetZoom,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white12,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '$percent%',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Zoom in button
          IconButton(
            icon: const Icon(Icons.add_circle_outline, color: Colors.white, size: 22),
            tooltip: 'Zoom In',
            padding: const EdgeInsets.all(4),
            constraints: const BoxConstraints(),
            onPressed: _currentScale < 7.95 ? _zoomIn : null,
          ),
          if (_currentScale > 1.15) ...[
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 6),
              height: 16,
              width: 1,
              color: Colors.white24,
            ),
            IconButton(
              icon: const Icon(Icons.fit_screen_rounded, color: accentGreen, size: 20),
              tooltip: 'Fit to Screen',
              padding: const EdgeInsets.all(4),
              constraints: const BoxConstraints(),
              onPressed: _resetZoom,
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget viewerWidget;

    if (_isViewRestricted) {
      viewerWidget = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, color: Colors.redAccent, size: 64),
              CommonSpaces.h16,
              const Text(
                'Access Restricted',
                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
              ),
              CommonSpaces.h8,
              const Text(
                'Your view permission for this file has been revoked or modified by the sender.',
                style: TextStyle(color: Colors.white70, fontSize: 13),
                textAlign: TextAlign.center,
              ),
              CommonSpaces.h20,
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white24,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.arrow_back, size: 16),
                label: const Text('Go Back'),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
        ),
      );
    } else if (_isLoading) {
      viewerWidget = const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Colors.white),
            CommonSpaces.h16,
            Text('Securing & Decrypting...', style: TextStyle(color: Colors.white70)),
          ],
        ),
      );
    } else if (_errorMessage != null) {
      viewerWidget = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.white54, size: 64),
              CommonSpaces.h16,
              Text(
                _errorMessage!,
                style: const TextStyle(color: Colors.white70),
                textAlign: TextAlign.center,
              ),
              CommonSpaces.h16,
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00D084),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                ),
                onPressed: () {
                  setState(() {
                    _errorMessage = null;
                    _isLoading = true;
                  });
                  _prepareAttachment();
                },
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    } else {
      final activePath = _decryptedTempFile?.path ?? SecureAttachmentService.resolveFullUrl(widget.url);
      var effectiveType = widget.type.toLowerCase();

      var nameCheck = widget.fileName.toLowerCase().trim();
      if (nameCheck.contains(' · ')) {
        nameCheck = nameCheck.split(' · ').first.trim();
      }
      if (nameCheck.contains('?')) {
        nameCheck = nameCheck.split('?').first.trim();
      }
      while (nameCheck.endsWith('.enc')) {
        nameCheck = nameCheck.substring(0, nameCheck.length - 4);
      }
      var pathCheck = activePath.toLowerCase().trim();
      if (pathCheck.contains('?')) {
        pathCheck = pathCheck.split('?').first.trim();
      }
      while (pathCheck.endsWith('.enc')) {
        pathCheck = pathCheck.substring(0, pathCheck.length - 4);
      }

      String ext = '';
      if (nameCheck.contains('.')) {
        ext = nameCheck.split('.').last.trim();
      } else if (pathCheck.contains('.')) {
        ext = pathCheck.split('.').last.trim();
      }
      ext = ext.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();

      // Only probe raw bytes if extension is missing or generic (e.g. bin/tmp/enc)
      if ((ext.isEmpty || ext == 'bin' || ext == 'tmp' || ext == 'enc') && !kIsWeb && File(activePath).existsSync()) {
        try {
          final probeBytes = File(activePath).openSync().readSync(32);
          final detected = SecureAttachmentService.detectExtensionFromBytes(probeBytes);
          if (detected.isNotEmpty) {
            ext = detected;
            final detectedType = SecureAttachmentService.getMediaTypeForExtension(detected);
            if (detectedType != 'file') {
              effectiveType = detectedType;
            }
          }
        } catch (_) {}
      }

      final lowerExt = ext.toLowerCase();
      if (['txt', 'text', 'json', 'csv', 'xml', 'md', 'log'].contains(lowerExt)) {
        effectiveType = 'text';
      } else if (['png', 'jpg', 'jpeg', 'gif', 'webp', 'svg', 'heic', 'bmp'].contains(lowerExt)) {
        effectiveType = 'image';
      } else if (['mp4', 'webm', 'avi', 'mov', 'mkv', '3gp', 'flv', 'm4v'].contains(lowerExt)) {
        effectiveType = 'video';
      } else if (['mp3', 'wav', 'm4a', 'aac', 'flac', 'opus', 'amr', 'wma', 'caf'].contains(lowerExt)) {
        effectiveType = 'audio';
      } else if (lowerExt == 'pdf') {
        effectiveType = 'pdf';
      } else if (lowerExt == 'doc' || lowerExt == 'docx') {
        effectiveType = 'word';
      } else if (lowerExt == 'xls' || lowerExt == 'xlsx') {
        effectiveType = 'excel';
      } else if (['ppt', 'pptx', 'zip', 'rar'].contains(lowerExt)) {
        effectiveType = 'file';
      } else if (lowerExt == 'ogg') {
        effectiveType = effectiveType == 'video' ? 'video' : 'audio';
      }

      if (effectiveType == 'image') {
        final isLocal = !kIsWeb && File(activePath).existsSync();
        viewerWidget = GestureDetector(
          onDoubleTapDown: _handleDoubleTapDown,
          onDoubleTap: _handleDoubleTap,
          child: InteractiveViewer(
            transformationController: _transformationController,
            minScale: 0.5,
            maxScale: 8.0,
            clipBehavior: Clip.none,
            child: Center(
              child: isLocal
                  ? Image.file(
                      File(activePath),
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) => const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(CommonIcons.brokenImage, color: Colors.white54, size: 64),
                            CommonSpaces.h16,
                            Text('Failed to load image', style: TextStyle(color: Colors.white70)),
                          ],
                        ),
                      ),
                    )
                  : CachedNetworkImage(
                      imageUrl: activePath,
                      fit: BoxFit.contain,
                      placeholder: (context, url) =>
                          const Center(child: CircularProgressIndicator(color: Colors.white)),
                      errorWidget: (context, url, error) {
                        if (!kIsWeb && File(widget.url).existsSync()) {
                          return Image.file(
                            File(widget.url),
                            fit: BoxFit.contain,
                          );
                        }
                        return const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(CommonIcons.brokenImage, color: Colors.white54, size: 64),
                              CommonSpaces.h16,
                              Text('Failed to load image', style: TextStyle(color: Colors.white70)),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        );
      } else if (effectiveType == 'video') {
        if (kIsWeb) {
          viewerWidget = Center(
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: createWebVideoView(activePath),
            ),
          );
        } else {
          viewerWidget = _MobileVideoPlayer(url: activePath, mediaId: _effectiveMediaId);
        }
      } else if (effectiveType == 'audio') {
        if (kIsWeb) {
          viewerWidget = Center(
            child: Card(
              color: Colors.grey.shade900,
              margin: const EdgeInsets.all(24),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(CommonIcons.audio, color: Colors.white70, size: 64),
                    CommonSpaces.h16,
                    Text(
                      widget.fileName,
                      style: context.bodyMedium.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    CommonSpaces.h24,
                    createWebAudioView(activePath),
                  ],
                ),
              ),
            ),
          );
        } else {
          viewerWidget = _MobileAudioPlayer(
            url: activePath,
            fileName: widget.fileName,
          );
        }
      } else if (effectiveType == 'text') {
        viewerWidget = _InAppTextViewer(
          filePath: activePath,
          fileName: widget.fileName,
        );
      } else if (effectiveType == 'pdf') {
        final isLocalFile = !kIsWeb && File(activePath).existsSync();
        if (isLocalFile) {
          viewerWidget = _InAppPdfViewer(
            filePath: activePath,
            fileName: widget.fileName,
          );
        } else {
          viewerWidget = _MobileDocumentViewer(
            url: activePath,
            fileName: widget.fileName,
            allowDownload: widget.isReadOnly ? false : widget.allowDownload,
            allowShare: widget.isReadOnly ? false : widget.allowShare,
            isReadOnly: widget.isReadOnly,
            onDownloadPressed: widget.onDownloadPressed,
          );
        }
      } else if (effectiveType == 'word') {
        final isLocalFile = !kIsWeb && File(activePath).existsSync();
        if (isLocalFile) {
          viewerWidget = InAppWordViewer(
            filePath: activePath,
            fileName: widget.fileName,
          );
        } else {
          viewerWidget = _MobileDocumentViewer(
            url: activePath,
            fileName: widget.fileName,
            allowDownload: widget.isReadOnly ? false : widget.allowDownload,
            allowShare: widget.isReadOnly ? false : widget.allowShare,
            isReadOnly: widget.isReadOnly,
            onDownloadPressed: widget.onDownloadPressed,
          );
        }
      } else if (effectiveType == 'excel') {
        final isLocalFile = !kIsWeb && File(activePath).existsSync();
        if (isLocalFile) {
          viewerWidget = InAppExcelViewer(
            filePath: activePath,
            fileName: widget.fileName,
          );
        } else {
          viewerWidget = _MobileDocumentViewer(
            url: activePath,
            fileName: widget.fileName,
            allowDownload: widget.isReadOnly ? false : widget.allowDownload,
            allowShare: widget.isReadOnly ? false : widget.allowShare,
            isReadOnly: widget.isReadOnly,
            onDownloadPressed: widget.onDownloadPressed,
          );
        }
      } else {
        // Document / other files
        if (kIsWeb) {
          viewerWidget = Container(
            padding: const EdgeInsets.all(16),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: createWebDocView(activePath),
            ),
          );
        } else {
          viewerWidget = _MobileDocumentViewer(
            url: activePath,
            fileName: widget.fileName,
            allowDownload: widget.isReadOnly ? false : widget.allowDownload,
            allowShare: widget.isReadOnly ? false : widget.allowShare,
            isReadOnly: widget.isReadOnly,
            onDownloadPressed: widget.onDownloadPressed,
          );
        }
      }
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.8),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(CommonIcons.close, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: widget.isViewOnce
            ? Row(
                children: [
                  const ViewOnceIconWidget(count: 1, isActive: true, size: 20),
                  CommonSpaces.w8,
                  Flexible(
                    child: Text(
                      'View Once',
                      style: context.titleMedium.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              )
            : Text(
                () {
                  var clean = widget.fileName;
                  while (clean.toLowerCase().endsWith('.enc')) {
                    clean = clean.substring(0, clean.length - 4);
                  }
                  return clean.isEmpty ? widget.fileName : clean;
                }(),
                style: context.titleMedium.copyWith(color: Colors.white, fontWeight: FontWeight.bold),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
        actions: widget.isReadOnly
            ? null
            : [
                if (!widget.isViewOnce && widget.isMe && !widget.isForwarded)
                  IconButton(
                    icon: const Icon(Icons.shield_outlined, color: Colors.white),
                    tooltip: 'Security & Protection',
                    onPressed: () {
                      if (getIt.isRegistered<StorageService>() &&
                          !getIt<StorageService>().isPaidPlan()) {
                        UpgradePlanBottomSheet.show(
                          context,
                          featureName: 'Shared File Logs',
                          description:
                              'Upgrade your plan to view detailed file share logs, lineage tracking, and recipient access history.',
                        );
                        return;
                      }
                      final idToUse = (widget.mediaId != null && widget.mediaId!.isNotEmpty)
                          ? widget.mediaId!
                          : '3fa85f64-5717-4562-b3fc-2c963f66afa6';
                      MediaProtectionBottomSheet.show(
                        context,
                        mediaId: idToUse,
                        fileName: widget.fileName,
                      );
                    },
                  ),
                CommonSpaces.w8,
              ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: SafeArea(
              child: viewerWidget,
            ),
          ),
          if (widget.type == 'image' && !_isLoading && _errorMessage == null)
            Positioned(
              bottom: 24,
              left: 0,
              right: 0,
              child: Center(
                child: _buildZoomControls(),
              ),
            ),
        ],
      ),
    );
  }
}

class _MobileDocumentViewer extends StatefulWidget {
  final String url;
  final String fileName;
  final bool allowDownload;
  final bool allowShare;
  final bool isReadOnly;
  final VoidCallback? onDownloadPressed;

  const _MobileDocumentViewer({
    required this.url,
    required this.fileName,
    this.allowDownload = true,
    this.allowShare = true,
    this.isReadOnly = false,
    this.onDownloadPressed,
  });

  @override
  State<_MobileDocumentViewer> createState() => _MobileDocumentViewerState();
}

class _MobileDocumentViewerState extends State<_MobileDocumentViewer> {
  WebViewController? _controller;
  bool _isLoading = true;
  bool _hasError = false;
  bool _isNativeBinaryDoc = false;
  String? _resolvedLocalPath;
  File? _tempFileToCleanup;

  @override
  void initState() {
    super.initState();
    _initializeController();
  }

  @override
  void dispose() {
    if (_tempFileToCleanup != null) {
      getIt<SecureAttachmentService>().cleanupTempFile(_tempFileToCleanup);
    }
    super.dispose();
  }

  String _cleanFileName() {
    var clean = widget.fileName.trim();
    while (clean.toLowerCase().endsWith('.enc')) {
      clean = clean.substring(0, clean.length - 4);
    }
    return clean.isEmpty ? 'document' : clean;
  }

  String _resolveExtension(String cleanName, String path) {
    final cleanPath = path.toLowerCase().replaceAll('file://', '').split('?').first;
    final lowerName = cleanName.toLowerCase();
    if (lowerName.contains('.')) {
      return lowerName.split('.').last.trim();
    }
    if (cleanPath.contains('.')) {
      return cleanPath.split('.').last.trim();
    }
    return '';
  }

  Future<void> _initializeController() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _hasError = false;
        _isNativeBinaryDoc = false;
      });
    }

    String path = widget.url.trim();
    final cleanName = _cleanFileName();
    final isRemote = path.startsWith('http://') || path.startsWith('https://');

    if (isRemote) {
      try {
        final downloaded = await getIt<SecureAttachmentService>().getDecryptedTempFileForViewing(
          url: path,
          fileName: cleanName,
        );
        _tempFileToCleanup = downloaded;
        path = downloaded.path;
      } catch (e) {
        debugPrint('MobileDocumentViewer: Remote download failed -> $e');
        if (mounted) {
          setState(() {
            _hasError = true;
            _isLoading = false;
          });
        }
        return;
      }
    }

    final cleanPath = path.replaceAll('file://', '');
    final localFile = File(cleanPath);
    if (!localFile.existsSync()) {
      if (mounted) {
        setState(() {
          _hasError = true;
          _isLoading = false;
        });
      }
      return;
    }

    _resolvedLocalPath = cleanPath;
    final ext = _resolveExtension(cleanName, cleanPath);

    // Native in-app viewers handle these formats directly in build()
    if (ext == 'pdf' ||
        ext == 'doc' ||
        ext == 'docx' ||
        ext == 'xls' ||
        ext == 'xlsx' ||
        ['txt', 'text', 'json', 'csv', 'xml', 'md', 'log'].contains(ext) ||
        ['jpg', 'jpeg', 'png', 'webp', 'gif', 'heic', 'bmp'].contains(ext)) {
      if (mounted) {
        setState(() {
          _isNativeBinaryDoc = true;
          _isLoading = false;
        });
      }
      return;
    }

    final canRenderInWebView = ext == 'html' ||
        ext == 'htm' ||
        (Platform.isIOS && ['ppt', 'pptx', 'rtf', 'pages', 'numbers', 'key'].contains(ext));

    if (!canRenderInWebView) {
      if (mounted) {
        setState(() {
          _isNativeBinaryDoc = true;
          _isLoading = false;
        });
      }
      return;
    }

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (String url) {
            if (mounted) setState(() => _isLoading = true);
          },
          onPageFinished: (String url) {
            if (mounted) setState(() => _isLoading = false);
          },
          onWebResourceError: (WebResourceError error) {
            debugPrint('WebView Error: ${error.description}');
            if (mounted) {
              setState(() {
                _hasError = true;
                _isLoading = false;
              });
            }
          },
        ),
      );

    debugPrint('MobileDocumentViewer: Loading local file in-app -> $cleanPath');
    _controller!.loadFile(cleanPath);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading && _controller == null) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Colors.white),
            SizedBox(height: 16),
            Text('Loading document...', style: TextStyle(color: Colors.white70)),
          ],
        ),
      );
    }

    final clean = _cleanFileName();
    final cleanPath = _resolvedLocalPath ?? widget.url.replaceAll('file://', '');
    final hasLocalFile = !cleanPath.startsWith('http://') &&
        !cleanPath.startsWith('https://') &&
        File(cleanPath).existsSync();
    final ext = _resolveExtension(clean, cleanPath);

    if (hasLocalFile && _isNativeBinaryDoc) {
      if (ext == 'pdf') {
        return _InAppPdfViewer(filePath: cleanPath, fileName: clean);
      }
      if (ext == 'doc' || ext == 'docx') {
        return InAppWordViewer(filePath: cleanPath, fileName: clean);
      }
      if (ext == 'xls' || ext == 'xlsx') {
        return InAppExcelViewer(filePath: cleanPath, fileName: clean);
      }
      if (['txt', 'text', 'json', 'csv', 'xml', 'md', 'log'].contains(ext)) {
        return _InAppTextViewer(filePath: cleanPath, fileName: clean);
      }
      if (['jpg', 'jpeg', 'png', 'webp', 'gif', 'heic', 'bmp'].contains(ext)) {
        return InteractiveViewer(
          minScale: 0.5,
          maxScale: 6.0,
          child: Center(
            child: Image.file(File(cleanPath), fit: BoxFit.contain),
          ),
        );
      }
    }

    if (_hasError || _isNativeBinaryDoc) {
      final isPdf = ext == 'pdf';
      final isVideo = ['mp4', 'mov', 'mkv', 'avi', '3gp', 'webm', 'flv', 'm4v'].contains(ext);
      final isAudio = ['mp3', 'wav', 'm4a', 'aac', 'ogg', 'opus', 'flac', 'amr'].contains(ext);
      final isImage = ['jpg', 'jpeg', 'png', 'webp', 'gif', 'heic', 'bmp', 'svg'].contains(ext);
      final isWord = ext == 'doc' || ext == 'docx';
      final isExcel = ext == 'xls' || ext == 'xlsx';
      final isPpt = ext == 'ppt' || ext == 'pptx';
      final isZip = ext == 'zip' || ext == 'rar' || ext == '7z' || ext == 'tar' || ext == 'gz';

      final icon = isPdf
          ? Icons.picture_as_pdf
          : isVideo
              ? Icons.videocam_rounded
              : isAudio
                  ? Icons.audio_file_rounded
                  : isImage
                      ? Icons.image_rounded
                      : isWord
                          ? Icons.description
                          : isExcel
                              ? Icons.table_chart
                              : isPpt
                                  ? Icons.slideshow
                                  : isZip
                                      ? Icons.folder_zip
                                      : Icons.insert_drive_file_rounded;

      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white54, size: 64),
              const SizedBox(height: 16),
              Text(
                clean,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                _hasError
                    ? 'Could not load this file in-app. Tap below to retry.'
                    : 'Preview is not available for .${ext.isEmpty ? 'bin' : ext} files inside the app.',
                style: const TextStyle(color: Colors.white70),
                textAlign: TextAlign.center,
              ),
              if (_hasError) ...[
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Retry'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00D084),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  ),
                  onPressed: _initializeController,
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (_controller == null) {
      return const Center(child: CircularProgressIndicator(color: Colors.white));
    }

    return Stack(
      children: [
        WebViewWidget(controller: _controller!),
        if (_isLoading)
          const Center(
            child: CircularProgressIndicator(color: Colors.white),
          ),
      ],
    );
  }
}

class _MobileAudioPlayer extends StatefulWidget {
  final String url;
  final String fileName;

  const _MobileAudioPlayer({
    required this.url,
    required this.fileName,
  });

  @override
  State<_MobileAudioPlayer> createState() => _MobileAudioPlayerState();
}

class _MobileAudioPlayerState extends State<_MobileAudioPlayer> {
  late final AudioPlayer _audioPlayer;
  bool _isInitialized = false;
  bool _isPlaying = false;
  bool _hasError = false;
  bool _isDragging = false;
  bool _isLooping = false;
  double _playbackRate = 1.0;

  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  Duration _dragPosition = Duration.zero;

  StreamSubscription? _durationSub;
  StreamSubscription? _positionSub;
  StreamSubscription? _playerCompleteSub;
  StreamSubscription? _playerStateSub;

  @override
  void initState() {
    super.initState();
    _initializePlayer();
  }

  Future<void> _initializePlayer() async {
    String cleanUrl = widget.url.trim();
    if (cleanUrl.isEmpty) {
      if (mounted) setState(() => _hasError = true);
      return;
    }

    if (cleanUrl.startsWith('file://')) {
      cleanUrl = cleanUrl.substring(7);
    }

    cleanUrl = SecureAttachmentService.resolveFullUrl(cleanUrl);

    try {
      _audioPlayer = AudioPlayer();

      try {
        await _audioPlayer.setAudioContext(
          AudioContext(
            android: const AudioContextAndroid(
              isSpeakerphoneOn: true,
              stayAwake: true,
              contentType: AndroidContentType.music,
              usageType: AndroidUsageType.media,
              audioFocus: AndroidAudioFocus.gainTransient,
            ),
            iOS: AudioContextIOS(
              category: AVAudioSessionCategory.playback,
              options: const {
                AVAudioSessionOptions.mixWithOthers,
              },
            ),
          ),
        );
      } catch (e) {
        debugPrint('_MobileAudioPlayer audio context config error: $e');
      }

      _durationSub = _audioPlayer.onDurationChanged.listen((d) {
        if (mounted && d > Duration.zero) {
          setState(() => _duration = d);
        }
      });

      _positionSub = _audioPlayer.onPositionChanged.listen((p) {
        if (mounted && !_isDragging) {
          setState(() => _position = p);
        }
      });

      _playerCompleteSub = _audioPlayer.onPlayerComplete.listen((_) {
        if (mounted) {
          setState(() {
            _isPlaying = false;
            _position = Duration.zero;
          });
          _audioPlayer.seek(Duration.zero);
        }
      });

      _playerStateSub = _audioPlayer.onPlayerStateChanged.listen((state) {
        if (mounted) {
          setState(() {
            _isPlaying = state == PlayerState.playing;
          });
        }
      });

      final isLocal = !kIsWeb && File(cleanUrl).existsSync();
      if (isLocal) {
        await _audioPlayer.setSource(DeviceFileSource(cleanUrl));
      } else if (cleanUrl.startsWith('http://') || cleanUrl.startsWith('https://')) {
        await _audioPlayer.setSource(UrlSource(cleanUrl));
      } else {
        debugPrint('_MobileAudioPlayer: URL is not local and not HTTP: $cleanUrl');
        if (mounted) setState(() => _hasError = true);
        return;
      }

      final d = await _audioPlayer.getDuration();
      if (d != null && d > Duration.zero && mounted) {
        setState(() => _duration = d);
      }

      if (mounted) {
        setState(() {
          _isInitialized = true;
        });
        // Auto play on open
        try {
          await _audioPlayer.resume();
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('_MobileAudioPlayer initialization error: $e');
      if (mounted) {
        setState(() => _hasError = true);
      }
    }
  }

  Future<void> _togglePlay() async {
    if (!_isInitialized) return;
    try {
      if (_isPlaying) {
        await _audioPlayer.pause();
      } else {
        if (_position >= _duration && _duration > Duration.zero) {
          await _audioPlayer.seek(Duration.zero);
        }
        await _audioPlayer.resume();
      }
    } catch (e) {
      debugPrint('_MobileAudioPlayer play/pause error: $e');
    }
  }

  Future<void> _seek(Duration pos) async {
    try {
      await _audioPlayer.seek(pos);
    } catch (e) {
      debugPrint('_MobileAudioPlayer seek error: $e');
    }
  }

  Future<void> _skip(int seconds) async {
    final target = _position + Duration(seconds: seconds);
    final clampedMs = target.inMilliseconds.clamp(
      0,
      _duration.inMilliseconds > 0 ? _duration.inMilliseconds : 0,
    );
    await _seek(Duration(milliseconds: clampedMs));
  }

  Future<void> _cyclePlaybackRate() async {
    const rates = [1.0, 1.25, 1.5, 2.0];
    final currentIndex = rates.indexOf(_playbackRate);
    final nextRate = rates[(currentIndex + 1) % rates.length];
    try {
      await _audioPlayer.setPlaybackRate(nextRate);
      if (mounted) {
        setState(() => _playbackRate = nextRate);
      }
    } catch (e) {
      debugPrint('_MobileAudioPlayer setPlaybackRate error: $e');
    }
  }

  Future<void> _toggleLoop() async {
    final newLoop = !_isLooping;
    try {
      await _audioPlayer.setReleaseMode(newLoop ? ReleaseMode.loop : ReleaseMode.stop);
      if (mounted) {
        setState(() => _isLooping = newLoop);
      }
    } catch (e) {
      debugPrint('_MobileAudioPlayer setReleaseMode error: $e');
    }
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (d.inHours > 0) {
      return '${d.inHours}:$minutes:$seconds';
    }
    return '$minutes:$seconds';
  }

  Widget _buildWaveform(double progress) {
    const barHeights = [
      8.0, 14.0, 20.0, 12.0, 26.0, 22.0, 16.0, 28.0, 24.0, 18.0,
      10.0, 26.0, 30.0, 18.0, 14.0, 22.0, 28.0, 12.0, 16.0, 24.0,
      30.0, 20.0, 14.0, 26.0, 18.0, 10.0, 16.0, 8.0,
    ];

    return SizedBox(
      height: 32,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: List.generate(barHeights.length, (index) {
          final barProgress = index / barHeights.length;
          final isPlayed = barProgress <= progress;
          return Container(
            width: 3.5,
            height: barHeights[index],
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: isPlayed
                  ? const Color(0xFF8B5CF6)
                  : Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(3),
              boxShadow: isPlayed
                  ? [
                      BoxShadow(
                        color: const Color(0xFF8B5CF6).withValues(alpha: 0.4),
                        blurRadius: 4,
                      ),
                    ]
                  : null,
            ),
          );
        }),
      ),
    );
  }

  @override
  void dispose() {
    _durationSub?.cancel();
    _positionSub?.cancel();
    _playerCompleteSub?.cancel();
    _playerStateSub?.cancel();
    _audioPlayer.stop();
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded, color: Colors.white54, size: 64),
              CommonSpaces.h16,
              const Text(
                'Failed to play audio file',
                style: TextStyle(color: Colors.white70, fontSize: 16),
                textAlign: TextAlign.center,
              ),
              CommonSpaces.h16,
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF8B5CF6),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  setState(() {
                    _hasError = false;
                    _isInitialized = false;
                  });
                  _initializePlayer();
                },
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    var cleanName = widget.fileName;
    while (cleanName.toLowerCase().endsWith('.enc')) {
      cleanName = cleanName.substring(0, cleanName.length - 4);
    }
    if (cleanName.isEmpty) cleanName = 'Audio Track';

    String extBadge = 'AUDIO';
    if (cleanName.contains('.')) {
      final ext = cleanName.split('.').last.toUpperCase();
      if (ext.length <= 5) extBadge = '$ext AUDIO';
    }

    final Duration effectivePos = _isDragging ? _dragPosition : _position;
    final double maxMs = _duration.inMilliseconds > 0 ? _duration.inMilliseconds.toDouble() : 1.0;
    final double currentMs = effectivePos.inMilliseconds.clamp(0, maxMs.toInt()).toDouble();
    final double progress = maxMs > 1.0 ? (currentMs / maxMs).clamp(0.0, 1.0) : 0.0;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 28),
            decoration: BoxDecoration(
              color: const Color(0xFF181E29),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.5),
                  blurRadius: 32,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Icon / Visualizer
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF8B5CF6), Color(0xFF6366F1)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF8B5CF6).withValues(alpha: 0.4),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.headphones_rounded,
                    color: Colors.white,
                    size: 44,
                  ),
                ),
                CommonSpaces.h20,

                // Title
                Text(
                  cleanName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    letterSpacing: -0.2,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                CommonSpaces.h8,

                // Badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF8B5CF6).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF8B5CF6).withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    extBadge,
                    style: const TextStyle(
                      color: Color(0xFFC4B5FD),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                CommonSpaces.h24,

                // Waveform indicator
                _buildWaveform(progress),
                CommonSpaces.h16,

                // Scrubbing Slider
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 4,
                    activeTrackColor: const Color(0xFF8B5CF6),
                    inactiveTrackColor: Colors.white12,
                    thumbColor: Colors.white,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                    overlayColor: const Color(0xFF8B5CF6).withValues(alpha: 0.25),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                  ),
                  child: Slider(
                    value: currentMs,
                    min: 0.0,
                    max: maxMs,
                    onChangeStart: (_) => _isDragging = true,
                    onChanged: (val) {
                      setState(() {
                        _dragPosition = Duration(milliseconds: val.round());
                      });
                    },
                    onChangeEnd: (val) {
                      _isDragging = false;
                      _seek(Duration(milliseconds: val.round()));
                    },
                  ),
                ),

                // Timestamps
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _formatDuration(effectivePos),
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        _formatDuration(_duration),
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                CommonSpaces.h20,

                // Control Buttons
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Speed button
                    InkWell(
                      onTap: _cyclePlaybackRate,
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          '${_playbackRate == 1.0 ? '1' : _playbackRate.toString()}x',
                          style: const TextStyle(
                            color: Color(0xFFC4B5FD),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),

                    // -10s
                    IconButton(
                      icon: const Icon(Icons.replay_10_rounded, color: Colors.white70, size: 28),
                      tooltip: 'Rewind 10s',
                      onPressed: () => _skip(-10),
                    ),

                    // Play / Pause
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [Color(0xFF8B5CF6), Color(0xFF6366F1)],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF8B5CF6).withValues(alpha: 0.45),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: !_isInitialized
                          ? const Center(
                              child: SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                              ),
                            )
                          : IconButton(
                              icon: Icon(
                                _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 34,
                              ),
                              onPressed: _togglePlay,
                            ),
                    ),

                    // +10s
                    IconButton(
                      icon: const Icon(Icons.forward_10_rounded, color: Colors.white70, size: 28),
                      tooltip: 'Forward 10s',
                      onPressed: () => _skip(10),
                    ),

                    // Loop button
                    IconButton(
                      icon: Icon(
                        _isLooping ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                        color: _isLooping ? const Color(0xFF8B5CF6) : Colors.white54,
                        size: 24,
                      ),
                      tooltip: _isLooping ? 'Looping enabled' : 'Looping disabled',
                      onPressed: _toggleLoop,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MobileVideoPlayer extends StatefulWidget {
  final String url;
  final String? mediaId;
  const _MobileVideoPlayer({required this.url, this.mediaId});

  @override
  State<_MobileVideoPlayer> createState() => _MobileVideoPlayerState();
}

class _MobileVideoPlayerState extends State<_MobileVideoPlayer> {
  VideoPlayerController? _controller;
  File? _tempDecryptedFile;
  File? _tempDownloadedFile;
  bool _isInitialized = false;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _initializePlayer();
  }

  Future<void> _initializePlayer() async {
    final cleanUrl = widget.url.trim();
    if (cleanUrl.isEmpty) {
      if (mounted) setState(() => _hasError = true);
      return;
    }

    try {
      if (_controller != null) {
        try {
          await _controller!.dispose();
        } catch (_) {}
        _controller = null;
      }
      if (_tempDecryptedFile != null) {
        try {
          await getIt<SecureAttachmentService>().cleanupTempFile(_tempDecryptedFile);
        } catch (_) {}
        _tempDecryptedFile = null;
      }
      if (_tempDownloadedFile != null) {
        try {
          await getIt<SecureAttachmentService>().cleanupTempFile(_tempDownloadedFile);
        } catch (_) {}
        _tempDownloadedFile = null;
      }

      final isLocal = !kIsWeb && File(cleanUrl).existsSync();
      String effectiveUrl = cleanUrl;
      if (!isLocal && !cleanUrl.startsWith('http://') && !cleanUrl.startsWith('https://')) {
        final local = SecureAttachmentService.findCachedLocalPath(cleanUrl) ??
            SecureAttachmentService.findLocalFile(pathOrKey: cleanUrl);
        if (local != null && File(local).existsSync()) {
          effectiveUrl = local;
        } else {
          final resolved = SecureAttachmentService.resolveFullUrl(cleanUrl);
          if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
            effectiveUrl = resolved;
          } else {
            debugPrint('_MobileVideoPlayer: URL is not a local file and not a valid HTTP URL -> $cleanUrl');
          }
        }
      }

      final bool isNowLocal = !kIsWeb && File(effectiveUrl).existsSync();

      // If local file is encrypted with .enc or AES ciphertext, decrypt to a temp file before initializing VideoPlayer
      if (isNowLocal && (effectiveUrl.toLowerCase().endsWith('.enc') || SecureAttachmentService.isFileEncryptedSync(effectiveUrl))) {
        try {
          var cleanName = effectiveUrl.split('/').last;
          while (cleanName.toLowerCase().endsWith('.enc')) {
            cleanName = cleanName.substring(0, cleanName.length - 4);
          }
          if (cleanName.isEmpty) cleanName = 'video.mp4';
          final decFile = await getIt<SecureAttachmentService>().decryptToTemporaryFile(
            encryptedFilePath: effectiveUrl,
            originalFileName: cleanName,
          );
          _tempDecryptedFile = decFile;
          effectiveUrl = decFile.path;
        } catch (e) {
          debugPrint('_MobileVideoPlayer: Error decrypting local video: $e');
        }
      }

      final bool isFinalLocal = !kIsWeb && File(effectiveUrl).existsSync();
      VideoPlayerController controller;
      if (isFinalLocal) {
        controller = VideoPlayerController.file(File(effectiveUrl));
      } else {
        if (!effectiveUrl.startsWith('http://') && !effectiveUrl.startsWith('https://')) {
          throw Exception('Invalid video playback URL: $effectiveUrl');
        }
        controller = VideoPlayerController.networkUrl(Uri.parse(effectiveUrl));
      }

      _controller = controller;

      await controller.initialize().timeout(
        const Duration(seconds: 35),
        onTimeout: () => throw TimeoutException('Video initialization timed out after 35 seconds'),
      );

      if (mounted) {
        setState(() {
          _isInitialized = true;
          _hasError = false;
        });
        controller.play();
        controller.setLooping(true);
      }
    } catch (e) {
      debugPrint('Video player initialization error: $e, attempting recovery/fallback...');

      final candidateMediaId = (widget.mediaId != null && widget.mediaId!.isNotEmpty && !widget.mediaId!.startsWith('temp_'))
          ? widget.mediaId
          : (SecureAttachmentService.findMediaId(cleanUrl) ??
              (RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(widget.mediaId ?? '') ? widget.mediaId : null));

      String? freshViewUrl;
      if (candidateMediaId != null && candidateMediaId.isNotEmpty) {
        try {
          freshViewUrl = await getIt<ChatRepository>().getMediaViewUrl(candidateMediaId);
        } catch (fetchError) {
          debugPrint('_MobileVideoPlayer: getMediaViewUrl error: $fetchError');
        }
      }

      final candidateRemoteUrl = (freshViewUrl != null && freshViewUrl.isNotEmpty)
          ? SecureAttachmentService.resolveFullUrl(freshViewUrl)
          : (cleanUrl.startsWith('http://') || cleanUrl.startsWith('https://')
              ? SecureAttachmentService.resolveFullUrl(cleanUrl)
              : null);

      if (candidateRemoteUrl != null && candidateRemoteUrl.isNotEmpty) {
        // Fallback 1: Try network streaming with freshViewUrl if different
        if (freshViewUrl != null && freshViewUrl != cleanUrl) {
          try {
            final freshController = VideoPlayerController.networkUrl(Uri.parse(candidateRemoteUrl));
            await freshController.initialize().timeout(const Duration(seconds: 25));
            if (mounted) {
              _controller?.dispose();
              _controller = freshController;
              setState(() {
                _isInitialized = true;
                _hasError = false;
              });
              freshController.play();
              freshController.setLooping(true);
              return;
            }
          } catch (netErr) {
            debugPrint('_MobileVideoPlayer: Fresh network stream also failed: $netErr, downloading to temp file');
          }
        }

        // Fallback 2: Direct network streaming failed or timed out. Download to temp file and play via VideoPlayerController.file!
        try {
          final tempDir = Directory.systemTemp;
          final String ext = cleanUrl.contains('.') ? cleanUrl.split('?').first.split('.').last.toLowerCase() : 'mp4';
          final localTempFile = File('${tempDir.path}/stream_cache_${DateTime.now().millisecondsSinceEpoch}.$ext');

          final dio = Dio(BaseOptions(
            connectTimeout: const Duration(seconds: 20),
            receiveTimeout: const Duration(seconds: 60),
          ));

          await dio.download(candidateRemoteUrl, localTempFile.path);

          if (localTempFile.existsSync() && localTempFile.lengthSync() > 0) {
            String playPath = localTempFile.path;
            if (SecureAttachmentService.isFileEncryptedSync(playPath)) {
              final decFile = await getIt<SecureAttachmentService>().decryptToTemporaryFile(
                encryptedFilePath: playPath,
                originalFileName: 'video.$ext',
              );
              _tempDecryptedFile = decFile;
              playPath = decFile.path;
            }

            final fileController = VideoPlayerController.file(File(playPath));
            await fileController.initialize().timeout(const Duration(seconds: 25));

            if (mounted) {
              _controller?.dispose();
              _controller = fileController;
              _tempDownloadedFile = localTempFile;
              setState(() {
                _isInitialized = true;
                _hasError = false;
              });
              fileController.play();
              fileController.setLooping(true);
              return;
            }
          }
        } catch (downloadErr) {
          debugPrint('_MobileVideoPlayer: Fallback temp download failed: $downloadErr');
        }
      }

      if (mounted) {
        setState(() {
          _hasError = true;
        });
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    if (_tempDecryptedFile != null) {
      try {
        getIt<SecureAttachmentService>().cleanupTempFile(_tempDecryptedFile);
      } catch (_) {}
    }
    if (_tempDownloadedFile != null) {
      try {
        getIt<SecureAttachmentService>().cleanupTempFile(_tempDownloadedFile);
      } catch (_) {}
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError || _controller == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.white54, size: 64),
              const SizedBox(height: 16),
              const Text(
                'Failed to play video',
                style: TextStyle(color: Colors.white70),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00D084),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                ),
                onPressed: () {
                  setState(() {
                    _hasError = false;
                    _isInitialized = false;
                  });
                  _initializePlayer();
                },
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (!_isInitialized) {
      return const Center(child: CircularProgressIndicator(color: Colors.white));
    }

    final controller = _controller!;
    return GestureDetector(
      onTap: () {
        setState(() {
          controller.value.isPlaying ? controller.pause() : controller.play();
        });
      },
      child: Center(
        child: Stack(
          alignment: Alignment.center,
          children: [
            AspectRatio(
              aspectRatio: controller.value.aspectRatio,
              child: VideoPlayer(controller),
            ),
            if (!controller.value.isPlaying)
              Container(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.3),
                  shape: BoxShape.circle,
                ),
                padding: const EdgeInsets.all(12),
                child: const Icon(Icons.play_arrow, color: Colors.white, size: 48),
              ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: VideoProgressIndicator(
                controller,
                allowScrubbing: true,
                colors: VideoProgressColors(
                  playedColor: Theme.of(context).primaryColor,
                  bufferedColor: Colors.white24,
                  backgroundColor: Colors.white10,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InAppTextViewer extends StatefulWidget {
  final String filePath;
  final String fileName;

  const _InAppTextViewer({
    required this.filePath,
    required this.fileName,
  });

  @override
  State<_InAppTextViewer> createState() => _InAppTextViewerState();
}

class _InAppTextViewerState extends State<_InAppTextViewer> {
  String? _content;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadFileContent();
  }

  Future<void> _loadFileContent() async {
    try {
      final cleanPath = widget.filePath.replaceAll('file://', '');
      final file = File(cleanPath);
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        final text = utf8.decode(bytes, allowMalformed: true);
        if (mounted) {
          setState(() {
            _content = text;
            _isLoading = false;
          });
        }
      } else {
        if (widget.filePath.startsWith('http://') || widget.filePath.startsWith('https://')) {
          final dio = Dio(BaseOptions(
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 30),
          ));
          final res = await dio.get<String>(
            widget.filePath,
            options: Options(responseType: ResponseType.plain),
          );
          if (mounted) {
            setState(() {
              _content = res.data ?? '';
              _isLoading = false;
            });
          }
        } else {
          if (mounted) {
            setState(() {
              _errorMessage = 'Text file not found on device';
              _isLoading = false;
            });
          }
        }
      }
    } catch (e) {
      debugPrint('_InAppTextViewer error: $e');
      if (mounted) {
        setState(() {
          _errorMessage = 'Could not load text file: $e';
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }

    if (_errorMessage != null || _content == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded, color: Colors.white54, size: 64),
              const SizedBox(height: 16),
              Text(
                _errorMessage ?? 'Unable to display text file',
                style: const TextStyle(color: Colors.white70),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00D084),
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  setState(() {
                    _isLoading = true;
                    _errorMessage = null;
                  });
                  _loadFileContent();
                },
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final lines = _content!.split('\n');
    final charCount = _content!.length;

    return Container(
      color: const Color(0xFF0F172A),
      child: Column(
        children: [
          // Info bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.5),
              border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF9800).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFFF9800).withValues(alpha: 0.4)),
                  ),
                  child: const Text(
                    'TEXT FILE',
                    style: TextStyle(
                      color: Color(0xFFFFB74D),
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${lines.length} lines • ${_formatBytes(charCount)}',
                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.copy_rounded, color: Colors.white70, size: 18),
                  tooltip: 'Copy all text',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _content!));
                  },
                ),
              ],
            ),
          ),
          // Scrollable Text Content
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Line numbers
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: List.generate(lines.length, (i) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            '${i + 1}',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.3),
                              fontFamily: 'monospace',
                              fontSize: 13,
                              height: 1.45,
                            ),
                          ),
                        );
                      }),
                    ),
                    Container(
                      width: 1,
                      margin: const EdgeInsets.symmetric(horizontal: 12),
                      color: Colors.white.withValues(alpha: 0.1),
                      height: (lines.length * 20.0).clamp(20.0, double.infinity),
                    ),
                    // Actual text
                    SelectableText(
                      _content!,
                      style: const TextStyle(
                        color: Color(0xFFF1F5F9),
                        fontFamily: 'monospace',
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _InAppPdfViewer extends StatefulWidget {
  final String filePath;
  final String fileName;

  const _InAppPdfViewer({
    required this.filePath,
    required this.fileName,
  });

  @override
  State<_InAppPdfViewer> createState() => _InAppPdfViewerState();
}

class _InAppPdfViewerState extends State<_InAppPdfViewer> {
  int _totalPages = 0;
  int _currentPage = 0;
  bool _isReady = false;
  String _errorMessage = '';
  bool _useWebViewFallback = false;
  WebViewController? _webViewController;
  int _reloadKey = 0;

  void _activateInAppWebViewFallback() {
    if (!Platform.isIOS) return;
    final cleanPath = widget.filePath.replaceAll('file://', '');
    final ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..loadFile(cleanPath);
    if (mounted) {
      setState(() {
        _webViewController = ctrl;
        _useWebViewFallback = true;
        _errorMessage = '';
      });
    }
  }

  Widget _buildPdfErrorView(BuildContext context) {
    var cleanName = widget.fileName;
    while (cleanName.toLowerCase().endsWith('.enc')) {
      cleanName = cleanName.substring(0, cleanName.length - 4);
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.picture_as_pdf, color: Colors.redAccent, size: 68),
            const SizedBox(height: 16),
            Text(
              cleanName,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 10),
            Text(
              _errorMessage.isNotEmpty ? _errorMessage : 'Unable to render this PDF in-app.',
              style: const TextStyle(color: Colors.white70, fontSize: 13),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              icon: const Icon(Icons.refresh, size: 20),
              label: const Text('Reload PDF', style: TextStyle(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00D084),
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () {
                setState(() {
                  _errorMessage = '';
                  _isReady = false;
                  _useWebViewFallback = false;
                  _reloadKey++;
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_useWebViewFallback && _webViewController != null) {
      return WebViewWidget(controller: _webViewController!);
    }

    if (_errorMessage.isNotEmpty) {
      return _buildPdfErrorView(context);
    }

    return Stack(
      children: [
        PDFView(
          key: ValueKey(_reloadKey),
          filePath: widget.filePath.replaceAll('file://', ''),
          enableSwipe: true,
          swipeHorizontal: false,
          autoSpacing: true,
          pageFling: true,
          pageSnap: true,
          defaultPage: _currentPage,
          fitPolicy: FitPolicy.WIDTH,
          preventLinkNavigation: false,
          onRender: (pages) {
            if (mounted) {
              setState(() {
                _totalPages = pages ?? 0;
                _isReady = true;
              });
            }
          },
          onError: (error) {
            if (Platform.isIOS) {
              _activateInAppWebViewFallback();
              return;
            }
            if (mounted) {
              setState(() {
                _errorMessage = error.toString();
              });
            }
          },
          onPageError: (page, error) {
            if (Platform.isIOS) {
              _activateInAppWebViewFallback();
              return;
            }
            if (mounted) {
              setState(() {
                _errorMessage = 'Page $page error: $error';
              });
            }
          },
          onPageChanged: (int? page, int? total) {
            if (mounted) {
              setState(() {
                _currentPage = page ?? 0;
              });
            }
          },
        ),
        if (!_isReady)
          const Center(
            child: CircularProgressIndicator(color: Colors.white),
          ),
        if (_isReady && _totalPages > 0)
          Positioned(
            bottom: 16,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white24),
                ),
                child: Text(
                  '${_currentPage + 1} / $_totalPages',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

