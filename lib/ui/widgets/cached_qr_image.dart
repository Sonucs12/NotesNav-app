import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'skeleton.dart';

class CachedQrImage extends StatefulWidget {
  const CachedQrImage({
    super.key,
    required this.url,
    this.size = 180,
  });

  final String url;
  final double size;

  @override
  State<CachedQrImage> createState() => _CachedQrImageState();
}

class _CachedQrImageState extends State<CachedQrImage> {
  File? _cachedFile;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant CachedQrImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
      _cachedFile = null;
    });
    try {
      final tmp = await getTemporaryDirectory();
      final dir = Directory(p.join(tmp.path, 'qr_cache'));
      if (!await dir.exists()) await dir.create(recursive: true);

      final hash = sha256.convert(utf8.encode(widget.url)).toString();
      final file = File(p.join(dir.path, '$hash.img'));

      if (await file.exists() && await file.length() > 0) {
        if (mounted) {
          setState(() {
            _cachedFile = file;
            _loading = false;
          });
        }
        return;
      }

      final res = await http
          .get(Uri.parse(widget.url))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode < 200 || res.statusCode >= 300 || res.bodyBytes.isEmpty) {
        throw HttpException('HTTP ${res.statusCode}');
      }

      await file.writeAsBytes(res.bodyBytes, flush: true);
      if (mounted) {
        setState(() {
          _cachedFile = file;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return SkeletonBox(width: widget.size, height: widget.size, radius: 8);
    }
    if (_failed || _cachedFile == null) {
      return SizedBox(
        width: widget.size,
        height: widget.size,
        child: const Center(child: Icon(Icons.qr_code_2, size: 64)),
      );
    }
    return Image.file(
      _cachedFile!,
      width: widget.size,
      height: widget.size,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => SizedBox(
        width: widget.size,
        height: widget.size,
        child: const Center(child: Icon(Icons.qr_code_2, size: 64)),
      ),
    );
  }
}
