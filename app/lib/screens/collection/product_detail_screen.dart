import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/models.dart';
import '../../theme/app_theme.dart';
import '../../utils/date_utils.dart';
import '../../widgets/common.dart';
import 'product_form_screen.dart';

/// Screen 6 - Detail Produk.
class ProductDetailScreen extends StatefulWidget {
  final String productId;
  const ProductDetailScreen({super.key, required this.productId});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  /// Data aplikasi dari Provider. listen: false = dipakai untuk aksi
  /// (simpan, hapus, muat); tampilan yang perlu ikut berubah memakai Consumer.
  late final AppStore store = Provider.of<AppStore>(context, listen: false);

  bool _busy = false;

  Future<void> _delete(Product product) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus produk?',
      message: '${product.name} akan dihapus permanen dari koleksi dan rutinitas. '
          'Riwayat rutinitas yang sudah tercatat tetap tersimpan.',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    final done = await runGuarded(context, () => store.deleteProduct(product.id));
    if (!mounted) return;
    if (done) {
      Navigator.pop(context);
      showMessage(context, 'Produk dihapus dari koleksi');
    } else {
      setState(() => _busy = false);
    }
  }

  Future<void> _toggle(Product product, bool value) async {
    setState(() => _busy = true);
    await runGuarded(context, () => store.setProductActive(product.id, value));
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppStore>(
      builder: (context, store, _) {
        final product = store.productById(widget.productId);
        if (product == null) return const Scaffold();
        final expiringSoon = product.daysLeft != null &&
            const {ExpiryStatus.expired, ExpiryStatus.red, ExpiryStatus.yellow}.contains(product.expiryStatus);

        return Scaffold(
          appBar: AppBar(
            title: const Text('Detail Produk'),
            actions: [
              IconButton(
                onPressed: _busy ? null : () => _delete(product),
                icon: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            children: [
              ProductThumb(product: product, size: double.infinity, height: 200, radius: 22),
              const SizedBox(height: 18),
              if (product.brand != null)
                Text(product.brand!, style: const TextStyle(color: AppColors.pink, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(product.name, style: AppText.serif(size: 22)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: [
                  Tag(product.timeLabel, icon: Icons.wb_sunny_outlined),
                  Tag.category(product.category.label),
                ],
              ),
              if (expiringSoon) ...[
                const SizedBox(height: 16),
                ExpiryWarning(daysLeft: product.daysLeft!),
              ],
              const SizedBox(height: 16),
              _InfoRow(icon: Icons.schedule_rounded, label: 'Waktu pemakaian', value: product.timeLabel),
              _InfoRow(icon: Icons.calendar_month_outlined, label: 'Jadwal pemakaian', value: product.scheduleLabel),
              _InfoRow(
                icon: Icons.lock_open_rounded,
                label: 'Tanggal dibuka',
                value: product.openedAt == null ? '-' : formatDdMmYyyy(product.openedAt!),
              ),
              _InfoRow(
                icon: Icons.event_busy_outlined,
                label: 'Tanggal kedaluwarsa',
                value: product.expiresAt == null ? '-' : formatDdMmYyyy(product.expiresAt!),
                valueColor: expiringSoon ? expiryColors(product.expiryStatus).$2 : AppColors.text,
              ),
              const SizedBox(height: 16),
              RoutineToggleCard(
                value: product.isActive,
                onChanged: _busy || product.sessions.isEmpty ? null : (v) => _toggle(product, v),
              ),
              const SizedBox(height: 24),
              RvpaButton(
                label: 'Edit Produk',
                icon: Icons.edit_outlined,
                onPressed: _busy
                    ? null
                    : () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => ProductFormScreen(product: product)),
                        ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color valueColor;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor = AppColors.text,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.pink),
          const SizedBox(width: 12),
          Text(label, style: const TextStyle(fontSize: 13, color: AppColors.textGrey)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: valueColor),
            ),
          ),
        ],
      ),
    );
  }
}
