import 'package:flutter/services.dart';

const MethodChannel shareChannel = MethodChannel('com.yunta.yunta/share');

/// Abre la hoja de compartir nativa. Devuelve false si no está disponible.
Future<bool> shareTextNative(String text) async {
  try {
    final shared = await shareChannel.invokeMethod<bool>('shareText', {
      'text': text,
    });
    return shared ?? false;
  } on MissingPluginException {
    return false;
  } on PlatformException {
    return false;
  }
}

Future<void> copyTextToClipboard(String text) async {
  await Clipboard.setData(ClipboardData(text: text));
}

Future<bool> shareInviteCode({required String groupName, required String code}) async {
  final text =
      'Unite a mi grupo "$groupName" en Yunta con el código de invitación: $code';
  final shared = await shareTextNative(text);
  if (!shared) {
    await copyTextToClipboard(text);
  }
  return shared;
}
