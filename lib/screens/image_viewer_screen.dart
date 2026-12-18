import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../models/issue.dart';
import '../services/device_files.dart';
import '../services/jira_api_service.dart';

/// A picture attachment, full screen, with pinch to zoom.
class ImageViewerScreen extends StatefulWidget {
  const ImageViewerScreen({
    super.key,
    required this.service,
    required this.attachment,
  });

  final JiraApiService service;
  final Attachment attachment;

  @override
  State<ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends State<ImageViewerScreen> {
  late Future<Uint8List> _bytes = _fetch();

  Future<Uint8List> _fetch() =>
      widget.service.fetchAttachment(widget.attachment.id);

  /// Hands the picture to the share sheet, or to another app to view.
  Future<void> _send({required bool share}) async {
    final messenger = ScaffoldMessenger.of(context);
    final file = widget.attachment;
    String? problem;
    try {
      final bytes = await _bytes;
      if (!mounted) return;
      final send = share ? shareFromDevice : openOnDevice;
      final sent = await send(
        id: file.id,
        name: file.filename,
        mimeType: file.mimeType,
        bytes: bytes,
      );
      if (!sent) problem = 'No app on this phone can take this picture.';
    } on JiraApiException catch (e) {
      problem = e.message;
    }
    if (problem != null) {
      messenger.showSnackBar(SnackBar(content: Text(problem)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.attachment.filename,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        actions: [
          IconButton(
            tooltip: 'Share',
            icon: const Icon(Icons.share_outlined),
            onPressed: () => _send(share: true),
          ),
          IconButton(
            tooltip: 'Open in another app',
            icon: const Icon(Icons.open_in_new),
            onPressed: () => _send(share: false),
          ),
        ],
      ),
      body: FutureBuilder<Uint8List>(
        future: _bytes,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: LoadingIndicator.contained());
          }
          final error = snapshot.error;
          if (error != null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('$error', textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => setState(() => _bytes = _fetch()),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }
          return InteractiveViewer(
            maxScale: 8,
            child: SizedBox.expand(
              child: Image.memory(
                snapshot.data!,
                fit: BoxFit.contain,
                semanticLabel: widget.attachment.filename,
                errorBuilder: (_, __, ___) => const Center(
                  child: Text('This picture cannot be shown.'),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
