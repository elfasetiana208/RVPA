import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/models.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';
import 'product_detail_screen.dart';
import 'product_form_screen.dart';

/// Screen 5 - Koleksi. Menampilkan produk yang belum dihapus.
class CollectionScreen extends StatefulWidget {
  const CollectionScreen({super.key});

  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<CollectionScreen> {
  ProductCategory? _category; // null = Semua

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Consumer<AppStore>(
          builder: (context, store, _) {
            final all = store.products;
            final products = _category == null ? all : all.where((p) => p.category == _category).toList();

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
              children: [
                Text('Koleksi', style: AppText.serif(size: 26)),
                const SizedBox(height: 4),
                Text(
                  '${all.length} produk · ${all.where((p) => p.isActive).length} masuk rutinitas',
                  style: AppText.caption,
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SelectChip(label: 'Semua', selected: _category == null, onTap: () => setState(() => _category = null)),
                    ...ProductCategory.values.map((c) => SelectChip(
                          label: c.label,
                          selected: c == _category,
                          onTap: () => setState(() => _category = c),
                        )),
                  ],
                ),
                const SizedBox(height: 18),
                if (products.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: Center(
                      child: Text(
                        all.isEmpty ? 'Belum ada produk. Tekan + untuk menambah.' : 'Belum ada produk di kategori ini',
                        style: AppText.caption,
                      ),
                    ),
                  )
                else
                  ...products.map((p) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _ProductTile(product: p),
                      )),
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ProductFormScreen()),
        ),
        backgroundColor: AppColors.pink,
        foregroundColor: Colors.white,
        shape: const CircleBorder(),
        child: const Icon(Icons.add_rounded, size: 30),
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  final Product product;
  const _ProductTile({required this.product});

  @override
  Widget build(BuildContext context) {
    final status = product.expiryStatus;
    final showExpiry = status == ExpiryStatus.expired || status == ExpiryStatus.red || status == ExpiryStatus.yellow;
    final (bg, fg) = expiryColors(status);
    return RvpaCard(
      padding: const EdgeInsets.all(10),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: product.id)),
      ),
      child: Row(
        children: [
          ProductThumb(product: product, size: 70),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (product.brand != null)
                  Text(
                    product.brand!,
                    style: TextStyle(fontSize: 11, color: product.isActive ? AppColors.pink : AppColors.textGrey),
                  ),
                const SizedBox(height: 2),
                Text(
                  product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Tag.category(product.category.label),
                    Tag(product.timeLabel),
                    if (showExpiry) Tag(expiryText(product.daysLeft), background: bg, foreground: fg),
                  ],
                ),
              ],
            ),
          ),
          // Titik hijau = masuk rutinitas, abu-abu = nonaktif
          Padding(
            padding: const EdgeInsets.only(left: 6, right: 4),
            child: Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: product.isActive ? const Color(0xFF3CC27A) : AppColors.textLight,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
