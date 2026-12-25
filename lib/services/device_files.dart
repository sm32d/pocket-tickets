import 'package:flutter/services.dart';

/// Hands downloaded attachments to other apps. See MainActivity.kt.
const _channel = MethodChannel('jira_mobile/files');

Future<({String name, Uint8List bytes})?> pickAttachment() async {
  final file = await _channel.invokeMapMethod<String, dynamic>('pick');
  if (file == null) return null;
  final name =
      (file['name'] as String).replaceAll(RegExp(r'[\x00-\x1f"\\/]'), '_');
  return (
    name: name.isEmpty ? 'attachment' : name,
    bytes: file['bytes'] as Uint8List
  );
}

/// Opens a file in whichever app handles its type. False if none does.
Future<bool> openOnDevice({
  required String id,
  required String name,
  required String? mimeType,
  required Uint8List bytes,
}) async {
  try {
    return await _channel.invokeMethod<bool>('open', {
          'id': id,
          'name': name,
          'mimeType': mimeType,
          'bytes': bytes,
        }) ??
        false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

/// Opens the system share sheet for a file. False if that fails.
Future<bool> shareFromDevice({
  required String id,
  required String name,
  required String? mimeType,
  required Uint8List bytes,
}) async {
  try {
    await _channel.invokeMethod<void>('share', {
      'id': id,
      'name': name,
      'mimeType': mimeType,
      'bytes': bytes,
    });
    return true;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

/// The legal pages on the app's website.
const termsPage = 'https://ptix.sume.uk/terms/';
const privacyPage = 'https://ptix.sume.uk/privacy/';

Future<bool> shareTicketLink(String url) async {
  try {
    return await _channel.invokeMethod<bool>('shareLink', {'url': url}) ??
        false;
  } on PlatformException {
    return false;
  }
}

/// Opens a web page in the browser. False if that fails.
Future<bool> openWebPage(String url) async {
  try {
    return await _channel.invokeMethod<bool>('openUrl', {'url': url}) ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

/// Deletes the copies made for other apps.
Future<void> clearOpenedFiles() async {
  try {
    await _channel.invokeMethod<void>('clear');
  } on PlatformException {
    // Android empties the cache folder itself when it needs the space.
  } on MissingPluginException {
    // Tests have no Android side.
  }
}
