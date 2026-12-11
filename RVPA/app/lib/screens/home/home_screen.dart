import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_store.dart';
import '../../data/models.dart';
import '../../theme/app_theme.dart';
import '../../utils/date_utils.dart';
import '../../widgets/common.dart';
import '../collection/product_detail_screen.dart';
import '../main_shell.dart';
import '../routine/routine_screen.dart';

/// Screen 4 - Beranda.
/// Kartu rutinitas membaca log hari ini, jadi angkanya selalu sama dengan
/// halaman Rutinitas dan kalender Skin Diary.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Consumer<AppStore>(
        builder: (context, store, _) {
          final now = today;
          final expiring = store.expiringProducts;
          return RefreshIndicator(
            color: AppColors.pink,
            onRefresh: () => runGuarded(context, () => store.loadDay(today)),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Hi, ${store.profile?.fullName ?? ''}!', style: AppText.serif(size: 26)),
                          const SizedBox(height: 4),
                          Text(formatFullDate(now), style: AppText.caption),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () => MainShell.goTo(context, MainShell.profileTab),
                      child: Avatar(photoPath: store.profile?.avatarPath, size: 44, background: AppColors.pinkSoft),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const Text('Rutinitas', style: AppText.section),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _RoutineCard(session: Session.morning, date: now)),
                    const SizedBox(width: 12),
                    Expanded(child: _RoutineCard(session: Session.evening, date: now)),
                  ],
                ),
                const SizedBox(height: 26),
                Row(
                  children: [
                    const Text('Kedaluwarsa', style: AppText.section),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => MainShell.goTo(context, MainShell.collectionTab),
                      child: const Text(
                        'Lihat koleksi',
                        style: TextStyle(fontSize: 12, color: AppColors.pink, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text('Produk yang kedaluwarsa dalam 90 hari ke depan.', style: AppText.tiny),
                const SizedBox(height: 12),
                if (expiring.isEmpty)
                  const RvpaCard(
                    child: Text('Tidak ada produk yang mendekati kedaluwarsa.', style: AppText.caption),
                  )
                else
                  ...expiring.take(5).map((p) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _ExpiringTile(product: p),
                      )),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _RoutineCard extends StatelessWidget {
  final Session session;
  final DateTime date;
  const _RoutineCard({required this.session, required this.date});

  @override
  Widget build(BuildContext context) {
    final isMorning = session == Session.morning;
    final progress = context.watch<AppStore>().progressFor(date);
    final total = progress?.totalFor(session) ?? 0;
    final done = progress?.doneFor(session) ?? 0;
    final bg = isMorning ? AppColors.yellow : AppColors.lilac;
    final accent = isMorning ? AppColors.yellowText : AppColors.lilacText;

    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => RoutineScreen(initialSession: session)),
      ),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: Icon(
                    isMorning ? Icons.wb_sunny_outlined : Icons.nightlight_outlined,
                    size: 18,
                    color: accent,
                  ),
                ),
                const Spacer(),
                const Icon(Icons.chevron_right_rounded, color: AppColors.text),
              ],
            ),
            const SizedBox(height: 14),
            Text('Rutinitas ${session.label}', style: AppText.label),
            const SizedBox(height: 2),
            Text(
              total == 0 ? 'Belum ada langkah' : '$done dari $total langkah',
              style: TextStyle(fontSize: 11, color: accent),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: total == 0 ? 0 : done / total,
                minHeight: 6,
                backgroundColor: Colors.white,
                color: AppColors.pink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpiringTile extends StatelessWidget {
  final Product product;
  const _ExpiringTile({required this.product});

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = expiryColors(product.expiryStatus);
    return RvpaCard(
      padding: const EdgeInsets.all(10),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: product.id)),
      ),
      child: Row(
        children: [
          ProductThumb(product: product, size: 52),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (product.brand != null)
                  Text(product.brand!, style: const TextStyle(fontSize: 11, color: AppColors.pink)),
                Text(
                  product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Tag(expiryText(product.daysLeft), background: bg, foreground: fg),
              ],
            ),
          ),
          Icon(Icons.warning_amber_rounded, color: fg),
          const SizedBox(width: 6),
        ],
      ),
    );
  }
}
