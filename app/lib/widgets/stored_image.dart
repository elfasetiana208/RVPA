import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_store.dart';
import '../data/models.dart';

/// Menampilkan foto yang tersimpan di Storage (atau memori pada mode demo).
/// Selama dimuat atau jika gagal, [placeholder] yang tampil.
class StoredImage extends StatelessWidget {
  final ImageBucket bucket;
  final String path;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget placeholder;

  const StoredImage({
    super.key,
    required this.bucket,
    required this.path,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    required this.placeholder,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ImageProvider?>(
      future: Provider.of<AppStore>(context, listen: false).image(bucket, path),
      builder: (context, snapshot) {
        final provider = snapshot.data;
        if (provider == null) return placeholder;
        return Image(
          image: provider,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (context, error, stack) => placeholder,
        );
      },
    );
  }
}
