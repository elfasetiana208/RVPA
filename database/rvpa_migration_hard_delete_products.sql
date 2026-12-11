-- ============================================================
-- RVPA migration: produk dihapus PERMANEN (hard delete)
-- Jalankan SEKALI di Supabase > SQL Editor, setelah rvpa_schema_v1_2.sql.
-- Aman dijalankan ulang.
--
-- Yang terjadi saat produk dihapus:
--   * jadwal produk (routine_schedules) ikut terhapus (on delete cascade)
--   * tugas hari ini yang belum dicentang ikut terhapus (trigger cleanup)
--   * riwayat rutinitas yang sudah ada TETAP ADA: product_id menjadi null,
--     nama/merek/kategori tetap terbaca dari kolom *_snapshot
-- ============================================================

-- 1. Izinkan user menghapus produk MILIKNYA SENDIRI saja.
drop policy if exists products_delete_own on public.products;
create policy products_delete_own
on public.products for delete
to authenticated
using (user_id = (select auth.uid()));

grant delete on public.products to authenticated;

comment on column public.products.deleted_at is
'Tidak dipakai lagi sejak migrasi hard delete (produk dihapus permanen). Dibiarkan agar data lama tetap terbaca.';
