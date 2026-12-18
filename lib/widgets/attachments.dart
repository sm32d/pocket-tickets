import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../models/issue.dart';
import '../screens/image_viewer_screen.dart';
import '../services/device_files.dart';
import '../services/jira_api_service.dart';
import 'open_from.dart';

/// Bigger files are left to Jira itself: they are held in memory here.
const _maxBytes = 30 * 1024 * 1024;

void _openImage(
  BuildContext context,
  JiraApiService service,
  Attachment attachment,
) {
  Navigator.of(context).push(
    OpenFromRoute<void>(
      origin: OpenOrigin.takeRectOrTouch(),
      radius: 16,
      tint: Colors.black,
      builder: (_) =>
          ImageViewerScreen(service: service, attachment: attachment),
    ),
  );
}

/// One attachment as a row. Tapping shows a picture here, and hands any
/// other file to an app that can read it.
class AttachmentTile extends StatefulWidget {
  const AttachmentTile({
    super.key,
    required this.service,
    required this.attachment,
  });

  final JiraApiService service;
  final Attachment attachment;

  @override
  State<AttachmentTile> createState() => _AttachmentTileState();
}

class _AttachmentTileState extends State<AttachmentTile> {
  bool _opening = false;

  Future<void> _open() async {
    final file = widget.attachment;
    final messenger = ScaffoldMessenger.of(context);
    void say(String message) =>
        messenger.showSnackBar(SnackBar(content: Text(message)));

    if (widget.service.isMock) return say('Sample files have nothing to open.');
    if (file.isImage) return _openImage(context, widget.service, file);
    if (file.sizeBytes > _maxBytes) {
      return say('Too large to open here. Open it in Jira.');
    }
    setState(() => _opening = true);
    try {
      final bytes = await widget.service.fetchAttachment(file.id);
      // Left the ticket while it downloaded: do not pop another app up.
      if (!mounted) return;
      final opened = await openOnDevice(
        id: file.id,
        name: file.filename,
        mimeType: file.mimeType,
        bytes: bytes,
      );
      if (!opened) say('No app on this phone can open this file.');
    } on JiraApiException catch (e) {
      say(e.message);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = widget.attachment;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: SizedBox.square(
        dimension: 48,
        child: _opening
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : file.isImage && !widget.service.isMock
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: _Preview(
                      service: widget.service,
                      attachment: file,
                      fit: BoxFit.cover,
                    ),
                  )
                : Icon(
                    file.isImage
                        ? Icons.image_outlined
                        : Icons.description_outlined,
                  ),
      ),
      title: Text(file.filename),
      subtitle: Text(file.sizeLabel),
      onTap: _opening ? null : _open,
    );
  }
}

/// A picture placed in a description or comment.
class InlineImage extends StatelessWidget {
  const InlineImage({
    super.key,
    required this.service,
    required this.attachment,
  });

  final JiraApiService service;
  final Attachment attachment;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      image: true,
      label: attachment.filename,
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            OpenOrigin.mark(context);
            _openImage(context, service, attachment);
          },
          child: SizedBox(
            height: 200,
            width: double.infinity,
            child: _Preview(
              service: service,
              attachment: attachment,
              fit: BoxFit.contain,
            ),
          ),
        ),
      ),
    );
  }
}

class _Preview extends StatefulWidget {
  const _Preview({
    required this.service,
    required this.attachment,
    required this.fit,
  });

  final JiraApiService service;
  final Attachment attachment;
  final BoxFit fit;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  late final Future<Uint8List> _bytes =
      widget.service.thumbnail(widget.attachment.id);

  static const _broken = Center(child: Icon(Icons.broken_image_outlined));

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: _bytes,
      builder: (context, snapshot) {
        if (snapshot.hasError) return _broken;
        final bytes = snapshot.data;
        if (bytes == null) {
          return const Center(child: Icon(Icons.image_outlined));
        }
        return Image.memory(
          bytes,
          fit: widget.fit,
          errorBuilder: (_, __, ___) => _broken,
        );
      },
    );
  }
}
