import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/issue.dart';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.attachment.filename,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      body: FutureBuilder<Uint8List>(
        future: _bytes,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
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
