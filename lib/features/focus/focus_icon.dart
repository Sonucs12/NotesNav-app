import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class FocusIcon extends StatelessWidget {
  const FocusIcon(this.id, {super.key, this.size = 30, this.image});
  final String id;
  final double size;
  final Uint8List? image;
  static const _channel = MethodChannel('notesnav/focus_icons');
  static final _cache = <String, Future<Uint8List?>>{};

  static Future<Uint8List?> load(String id) {
    if (_cache.length >= 96) _cache.remove(_cache.keys.first);
    return _cache.putIfAbsent(id, () async {
      try {
        return await _channel.invokeMethod<Uint8List>('icon', id);
      } on PlatformException {
        return null;
      } on MissingPluginException {
        return null;
      }
    });
  }

  static void reset() => _cache.clear();

  Widget _icon(Uint8List? bytes) => bytes == null
      ? Icon(Icons.apps_rounded, size: size)
      : Image.memory(bytes, width: size, height: size, excludeFromSemantics: true,
          errorBuilder: (_, __, ___) => Icon(Icons.apps_rounded, size: size));

  @override
  Widget build(BuildContext context) => image != null ? _icon(image)
    : FutureBuilder<Uint8List?>(future: load(id),
        builder: (_, value) => _icon(value.data));
}
