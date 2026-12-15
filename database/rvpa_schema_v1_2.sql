-- ============================================================
-- RVPA - Supabase PostgreSQL Schema
-- Version: 1.2
--
-- Decisions:
--   1) Products are hard-deleted (see section PRODUCTS policies).
--      Routine history survives via *_snapshot columns.
--   2) Skin Diary progress is combined (morning + evening).
--   3) Expiry status: green > 90 days; yellow 16-90 days;
--      red 0-15 days; expired < 0 days.
--   4) Face photos are never stored in Supabase.
--   5) "Today" follows Asia/Jakarta (WIB), not the server's UTC date.
--
-- Changes from v1.1:
--   * rvpa_local_today(): WIB date used by the routine generator and
--     the expiry view (fixes the off-by-one day between 00:00-07:00 WIB).
--   * rvpa_cleanup_routine_logs(): when a schedule is deactivated, its
--     repeat days change, or it is deleted, unfinished logs from today
--     onward are removed so progress only counts tasks the user can see.
--     Finished logs and all past logs stay as history.
--   * rvpa_prepare_routine_log(): ownership checks run on INSERT only,
--     so cascaded deletes (account/product/schedule) no longer fail.
--   * Index on routine_schedules(product_id).
--
-- Run this script in Supabase SQL Editor. It preserves unrelated tables.
-- RVPA helper functions, triggers, and Storage buckets use RVPA-specific
-- names. Back up the database before applying it to a used project.
-- ============================================================

begin;

-- ------------------------------------------------------------
-- 0. Helpers
-- ------------------------------------------------------------

-- Validate weekday arrays. ISO weekday: 1=Monday ... 7=Sunday.
-- Empty array is allowed only for one-time reminders.
create or replace function public.rvpa_is_valid_weekday_array(
    p_days smallint[],
    p_allow_empty boolean default false
)
returns boolean
language sql
immutable
parallel safe
set search_path = pg_catalog, public
as $$
    select
        p_days is not null
        and cardinality(p_days) <= 7
        and (p_allow_empty or cardinality(p_days) >= 1)
        and cardinality(p_days) = (
            select count(distinct d)::integer
            from unnest(p_days) as days(d)
        )
        and coalesce(
            (
                select bool_and(d between 1 and 7)
                from unnest(p_days) as days(d)
            ),
            true
        );
$$;

-- Current date in WIB (Asia/Jakarta).
create or replace function public.rvpa_local_today()
returns date
language sql
stable
set search_path = pg_catalog, public
as $$
    select (now() at time zone 'Asia/Jakarta')::date;
$$;

-- ------------------------------------------------------------
-- 1. PROFILES
-- One profile per Supabase Auth user.
-- Email/password remain in auth.users, never in this table.
-- ------------------------------------------------------------

create table if not exists public.profiles (
    id uuid primary key references auth.users(id) on delete cascade,
    full_name text not null default '',
    age smallint,
    gender text,
    skin_type text,
    avatar_path text,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),

    constraint profiles_full_name_length
        check (char_length(full_name) <= 100),

    constraint profiles_age_range
        check (age is null or age between 1 and 120),

    constraint profiles_gender_check
        check (
            gender is null
            or gender in ('female', 'male')
        ),

    constraint profiles_skin_type_check
        check (
            skin_type is null
            or skin_type in (
                'normal', 'oily', 'dry', 'combination',
                'sensitive', 'unknown'
            )
        )
);

comment on table public.profiles is
'RVPA user profile. Authentication credentials are managed by Supabase Auth.';
comment on column public.profiles.avatar_path is
'Private Storage object path, normally <auth-user-uuid>/<filename>.';

-- ------------------------------------------------------------
-- 2. PRODUCTS
-- Hard delete from the app. deleted_at is kept only for old data.
-- ------------------------------------------------------------

create table if not exists public.products (
    id uuid primary key default gen_random_uuid(),
    user_id uuid not null default auth.uid()
        references auth.users(id) on delete cascade,

    name text not null,
    brand text,
    category text not null,
    photo_path text,

    opened_at date,
    expires_at date,

    deleted_at timestamptz,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),

    constraint products_name_not_blank
        check (char_length(btrim(name)) > 0),

    constraint products_category_check
        check (
            category in (
                'cleanser', 'toner', 'serum',
                'moisturizer', 'sunscreen', 'other'
            )
        ),

    constraint products_date_order_check
        check (
            opened_at is null
            or expires_at is null
            or expires_at >= opened_at
        ),

    -- Composite key allows schedules to enforce same-user ownership.
    constraint products_id_user_unique unique (id, user_id)
);

comment on table public.products is
'Skincare products owned by a user. Deleted permanently (hard delete) from the app.';
comment on column public.products.deleted_at is
'No longer used: products are hard-deleted. Kept so old data stays readable.';
comment on column public.products.photo_path is
'Private Storage object path; never store image binary data in PostgreSQL.';

-- ------------------------------------------------------------
-- 3. ROUTINE_SCHEDULES
-- One schedule per product and session. Repeat days use ISO 1-7.
-- A product can have one morning schedule and one evening schedule.
-- is_active is the app's "Masuk ke rutinitas" toggle.
-- ------------------------------------------------------------

create table if not exists public.routine_schedules (
    id uuid primary key default gen_random_uuid(),
    user_id uuid not null default auth.uid()
        references auth.users(id) on delete cascade,
    product_id uuid not null,

    session text not null,
    repeat_days smallint[] not null
        default array[1,2,3,4,5,6,7]::smallint[],
    step_order integer not null default 1,
    is_active boolean not null default true,

    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),

    constraint routine_schedules_session_check
        check (session in ('morning', 'evening')),

    constraint routine_schedules_repeat_days_check
        check (public.rvpa_is_valid_weekday_array(repeat_days, false)),

    constraint routine_schedules_step_order_check
        check (step_order >= 1),

    constraint routine_schedules_user_product_session_unique
        unique (user_id, product_id, session),

    constraint routine_schedules_product_owner_fk
        foreign key (product_id, user_id)
        references public.products(id, user_id)
        on delete cascade
);

comment on table public.routine_schedules is
'Recurring product-use schedule. This is the plan, not proof that a step was completed.';
comment on column public.routine_schedules.repeat_days is
'ISO weekdays: 1=Monday, 2=Tuesday, ..., 7=Sunday.';
comment on column public.routine_schedules.step_order is
'Order in the routine. The app derives it from the category: cleanser 1, toner 2, serum 3, moisturizer 4, sunscreen 5, other 6.';

-- ------------------------------------------------------------
-- 4. ROUTINE_LOGS
-- One generated task per schedule per date.
-- Product name/brand/category snapshots preserve history.
-- Logs are not physically deleted through the client.
-- ------------------------------------------------------------

create table if not exists public.routine_logs (
    id uuid primary key default gen_random_uuid(),
    user_id uuid not null default auth.uid()
        references auth.users(id) on delete cascade,

    routine_schedule_id uuid
        references public.routine_schedules(id) on delete set null,
    product_id uuid
        references public.products(id) on delete set null,

    routine_date date not null,
    session text not null,

    product_name_snapshot text not null,
    brand_snapshot text,
    category_snapshot text,
    step_order integer not null default 1,

    is_done boolean not null default false,
    completed_at timestamptz,

    created_at timestamptz not null default now(),

    constraint routine_logs_session_check
        check (session in ('morning', 'evening')),

    constraint routine_logs_step_order_check
        check (step_order >= 1),

    constraint routine_logs_product_name_check
        check (char_length(btrim(product_name_snapshot)) > 0)
);

comment on table public.routine_logs is
'Daily routine task history. Snapshot fields preserve the displayed history if a product or schedule is later removed.';
comment on column public.routine_logs.completed_at is
'Set automatically when is_done changes to true; cleared when unchecked.';

-- A schedule can generate only one log for a given date.
-- NULL schedule IDs are permitted for preserved historical records.
create unique index if not exists routine_logs_schedule_date_unique
    on public.routine_logs (routine_schedule_id, routine_date)
    where routine_schedule_id is not null;

-- ------------------------------------------------------------
-- 5. DIARY_ENTRIES
-- One user diary entry per date. Progress is derived from logs,
-- not manually stored in this table.
-- ------------------------------------------------------------

create table if not exists public.diary_entries (
    id uuid primary key default gen_random_uuid(),
    user_id uuid not null default auth.uid()
        references auth.users(id) on delete cascade,

    entry_date date not null,
    notes text,

    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),

    constraint diary_entries_one_per_user_date
        unique (user_id, entry_date)
);

comment on table public.diary_entries is
'User-written daily notes. Routine progress is calculated from routine_logs.';
comment on column public.diary_entries.notes is
'Manual diary note. Progress percentage is not stored here.';

-- ------------------------------------------------------------
-- 6. REMINDERS
-- Empty repeat_days means one-time reminder and requires remind_date.
-- Non-empty repeat_days means recurring reminder and remind_date is NULL.
-- ------------------------------------------------------------

create table if not exists public.reminders (
    id uuid primary key default gen_random_uuid(),
    user_id uuid not null default auth.uid()
        references auth.users(id) on delete cascade,

    name text not null,
    remind_time time not null,
    timezone_name text not null default 'Asia/Jakarta',

    repeat_days smallint[] not null
        default array[1,2,3,4,5,6,7]::smallint[],
    remind_date date,

    note text,
    is_active boolean not null default true,

    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),

    constraint reminders_name_not_blank
        check (char_length(btrim(name)) > 0),

    constraint reminders_repeat_days_check
        check (public.rvpa_is_valid_weekday_array(repeat_days, true)),

    constraint reminders_one_time_or_recurring_check
        check (
            (
                cardinality(repeat_days) = 0
                and remind_date is not null
            )
            or
            (
                cardinality(repeat_days) > 0
                and remind_date is null
            )
        )
);

comment on table public.reminders is
'Reminder settings synchronized through Supabase. Actual notifications are scheduled locally on each device.';
comment on column public.reminders.timezone_name is
'IANA timezone name, e.g. Asia/Jakarta.';
comment on column public.reminders.repeat_days is
'ISO weekdays 1-7. Empty array represents a one-time reminder.';

-- ------------------------------------------------------------
-- 7. SCAN_RESULTS
-- Metadata only. Do not add a face photo, image URL, or base64 field.
-- ------------------------------------------------------------

create table if not exists public.scan_results (
    id uuid primary key default gen_random_uuid(),
    user_id uuid not null default auth.uid()
        references auth.users(id) on delete cascade,

    scanned_at timestamptz not null default now(),
    result_label text not null,
    confidence_score numeric(5,4),
    model_version text,
    inference_ms integer,

    created_at timestamptz not null default now(),

    constraint scan_results_label_check
        check (result_label in ('acne_indicated', 'no_acne_indicated')),

    constraint scan_results_confidence_check
        check (
            confidence_score is null
            or confidence_score between 0 and 1
        ),

    constraint scan_results_inference_check
        check (inference_ms is null or inference_ms >= 0)
);

comment on table public.scan_results is
'Saved skin-analysis metadata only. Face photos are processed on-device and are not uploaded or stored.';

-- ------------------------------------------------------------
-- 8. COMMON updated_at TRIGGER
-- ------------------------------------------------------------

create or replace function public.rvpa_set_updated_at()
returns trigger
language plpgsql
set search_path = pg_catalog, public
as $$
begin
    new.updated_at := now();
    return new;
end;
$$;

drop trigger if exists trg_profiles_updated_at on public.profiles;
create trigger trg_profiles_updated_at
before update on public.profiles
for each row execute function public.rvpa_set_updated_at();

drop trigger if exists trg_products_updated_at on public.products;
create trigger trg_products_updated_at
before update on public.products
for each row execute function public.rvpa_set_updated_at();

drop trigger if exists trg_routine_schedules_updated_at on public.routine_schedules;
create trigger trg_routine_schedules_updated_at
before update on public.routine_schedules
for each row execute function public.rvpa_set_updated_at();

drop trigger if exists trg_diary_entries_updated_at on public.diary_entries;
create trigger trg_diary_entries_updated_at
before update on public.diary_entries
for each row execute function public.rvpa_set_updated_at();

drop trigger if exists trg_reminders_updated_at on public.reminders;
create trigger trg_reminders_updated_at
before update on public.reminders
for each row execute function public.rvpa_set_updated_at();

-- ------------------------------------------------------------
-- 9. AUTH TRIGGER: create profile after signup
-- Flutter sends full_name in signUp data.
-- ------------------------------------------------------------

create or replace function public.rvpa_handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    insert into public.profiles (id, full_name)
    values (
        new.id,
        left(
            coalesce(
                new.raw_user_meta_data ->> 'full_name',
                new.raw_user_meta_data ->> 'name',
                ''
            ),
            100
        )
    )
    on conflict (id) do nothing;

    return new;
end;
$$;

drop trigger if exists rvpa_on_auth_user_created on auth.users;
create trigger rvpa_on_auth_user_created
after insert on auth.users
for each row execute function public.rvpa_handle_new_user();

-- ------------------------------------------------------------
-- 10. SOFT DELETE PRODUCT -> DEACTIVATE ITS ROUTINE SCHEDULES
-- Existing routine logs remain intact (see section 12 for today's
-- unfinished tasks). Restoring a product does not reactivate schedules.
-- ------------------------------------------------------------

create or replace function public.rvpa_deactivate_product_schedules()
returns trigger
language plpgsql
set search_path = pg_catalog, public
as $$
begin
    if old.deleted_at is null and new.deleted_at is not null then
        update public.routine_schedules
        set is_active = false
        where product_id = new.id
          and user_id = new.user_id
          and is_active = true;
    end if;

    return new;
end;
$$;

drop trigger if exists trg_product_soft_delete_schedules on public.products;
create trigger trg_product_soft_delete_schedules
after update of deleted_at on public.products
for each row
when (old.deleted_at is distinct from new.deleted_at)
execute function public.rvpa_deactivate_product_schedules();

-- ------------------------------------------------------------
-- 11. ROUTINE LOG VALIDATION AND COMPLETION TIMESTAMP
-- History fields cannot change. References may only become NULL
-- (when a parent row is deleted). Ownership is checked on INSERT;
-- an UPDATE cannot point a log at another schedule or product, so the
-- check is not repeated there. This keeps cascaded deletes working.
-- ------------------------------------------------------------

create or replace function public.rvpa_prepare_routine_log()
returns trigger
language plpgsql
set search_path = pg_catalog, public
as $$
declare
    v_schedule_user_id uuid;
    v_schedule_product_id uuid;
    v_product_user_id uuid;
begin
    if tg_op = 'UPDATE' then
        if new.user_id is distinct from old.user_id
           or new.routine_date is distinct from old.routine_date
           or new.session is distinct from old.session
           or new.product_name_snapshot is distinct from old.product_name_snapshot
           or new.brand_snapshot is distinct from old.brand_snapshot
           or new.category_snapshot is distinct from old.category_snapshot
           or new.step_order is distinct from old.step_order then
            raise exception 'Routine log history fields cannot be changed.';
        end if;

        if new.routine_schedule_id is distinct from old.routine_schedule_id
           and not (
               old.routine_schedule_id is not null
               and new.routine_schedule_id is null
           ) then
            raise exception 'Routine schedule reference cannot be changed.';
        end if;

        if new.product_id is distinct from old.product_id
           and not (
               old.product_id is not null
               and new.product_id is null
           ) then
            raise exception 'Routine product reference cannot be changed.';
        end if;

        if new.is_done then
            if old.is_done then
                new.completed_at := old.completed_at;
            else
                new.completed_at := now();
            end if;
        else
            new.completed_at := null;
        end if;

        return new;
    end if;

    -- INSERT
    if new.is_done then
        new.completed_at := coalesce(new.completed_at, now());
    else
        new.completed_at := null;
    end if;

    if new.routine_schedule_id is not null then
        select rs.user_id, rs.product_id
        into v_schedule_user_id, v_schedule_product_id
        from public.routine_schedules rs
        where rs.id = new.routine_schedule_id;

        if not found then
            raise exception 'Routine schedule does not exist.';
        end if;

        if v_schedule_user_id <> new.user_id then
            raise exception 'Routine schedule belongs to another user.';
        end if;

        if new.product_id is null then
            new.product_id := v_schedule_product_id;
        elsif new.product_id <> v_schedule_product_id then
            raise exception 'Routine log product does not match its schedule.';
        end if;
    end if;

    if new.product_id is not null then
        select p.user_id
        into v_product_user_id
        from public.products p
        where p.id = new.product_id;

        if not found or v_product_user_id <> new.user_id then
            raise exception 'Routine log product belongs to another user or does not exist.';
        end if;
    end if;

    return new;
end;
$$;

drop trigger if exists trg_rvpa_prepare_routine_log on public.routine_logs;
create trigger trg_rvpa_prepare_routine_log
before insert or update on public.routine_logs
for each row execute function public.rvpa_prepare_routine_log();

-- ------------------------------------------------------------
-- 12. KEEP TODAY'S TASK LIST IN SYNC WITH SCHEDULES
-- When a schedule is turned off, its repeat days change, or it is
-- deleted, unfinished logs from today onward that no longer apply are
-- removed. Finished logs and past logs are kept as history.
-- SECURITY DEFINER: the client has no DELETE right on routine_logs.
-- ------------------------------------------------------------

create or replace function public.rvpa_cleanup_routine_logs()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
    if tg_op = 'DELETE' then
        delete from public.routine_logs rl
        where rl.routine_schedule_id = old.id
          and rl.is_done = false
          and rl.routine_date >= public.rvpa_local_today();
        return old;
    end if;

    delete from public.routine_logs rl
    where rl.routine_schedule_id = new.id
      and rl.is_done = false
      and rl.routine_date >= public.rvpa_local_today()
      and (
          new.is_active = false
          or not (
              new.repeat_days @> array[
                  extract(isodow from rl.routine_date)::smallint
              ]
          )
      );
    return new;
end;
$$;

drop trigger if exists trg_rvpa_schedule_cleanup_update on public.routine_schedules;
create trigger trg_rvpa_schedule_cleanup_update
after update of is_active, repeat_days on public.routine_schedules
for each row
when (
    old.is_active is distinct from new.is_active
    or old.repeat_days is distinct from new.repeat_days
)
execute function public.rvpa_cleanup_routine_logs();

drop trigger if exists trg_rvpa_schedule_cleanup_delete on public.routine_schedules;
create trigger trg_rvpa_schedule_cleanup_delete
before delete on public.routine_schedules
for each row execute function public.rvpa_cleanup_routine_logs();

-- ------------------------------------------------------------
-- 13. DAILY ROUTINE GENERATOR
-- Call when opening Home/Routine for today (device local date).
-- Idempotent: repeated calls do not create duplicate tasks.
-- Only call it for today: calling it for a past date would invent
-- history from today's schedules.
-- ------------------------------------------------------------

create or replace function public.rvpa_ensure_daily_routine_logs(
    p_routine_date date default public.rvpa_local_today()
)
returns integer
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
    v_user_id uuid;
    v_inserted integer;
begin
    v_user_id := auth.uid();

    if v_user_id is null then
        raise exception 'Authentication required.';
    end if;

    if p_routine_date is null then
        raise exception 'Routine date cannot be NULL.';
    end if;

    insert into public.routine_logs (
        user_id,
        routine_schedule_id,
        product_id,
        routine_date,
        session,
        product_name_snapshot,
        brand_snapshot,
        category_snapshot,
        step_order,
        is_done
    )
    select
        rs.user_id,
        rs.id,
        p.id,
        p_routine_date,
        rs.session,
        p.name,
        p.brand,
        p.category,
        rs.step_order,
        false
    from public.routine_schedules rs
    join public.products p
      on p.id = rs.product_id
     and p.user_id = rs.user_id
    where rs.user_id = v_user_id
      and rs.is_active = true
      and p.deleted_at is null
      and rs.repeat_days @> array[
          extract(isodow from p_routine_date)::smallint
      ]
    on conflict (routine_schedule_id, routine_date)
        where routine_schedule_id is not null
    do nothing;

    get diagnostics v_inserted = row_count;
    return v_inserted;
end;
$$;

comment on function public.rvpa_ensure_daily_routine_logs(date) is
'Creates missing daily routine logs for the authenticated user and date. Returns number of inserted tasks.';

-- ------------------------------------------------------------
-- 14. VIEW: DAILY ROUTINE PROGRESS
-- Combined progress = morning + evening.
-- NULL percentage means no scheduled task for that period/date.
-- ------------------------------------------------------------

create or replace view public.v_routine_daily_progress
with (security_invoker = true)
as
select
    rl.user_id,
    rl.routine_date,

    count(*)::integer as total_steps,
    count(*) filter (where rl.is_done)::integer as completed_steps,

    round(
        100.0 * count(*) filter (where rl.is_done)
        / nullif(count(*), 0),
        1
    ) as progress_percent,

    count(*) filter (where rl.session = 'morning')::integer
        as morning_total,

    count(*) filter (
        where rl.session = 'morning' and rl.is_done
    )::integer as morning_completed,

    round(
        100.0 * count(*) filter (
            where rl.session = 'morning' and rl.is_done
        )
        / nullif(count(*) filter (where rl.session = 'morning'), 0),
        1
    ) as morning_progress_percent,

    count(*) filter (where rl.session = 'evening')::integer
        as evening_total,

    count(*) filter (
        where rl.session = 'evening' and rl.is_done
    )::integer as evening_completed,

    round(
        100.0 * count(*) filter (
            where rl.session = 'evening' and rl.is_done
        )
        / nullif(count(*) filter (where rl.session = 'evening'), 0),
        1
    ) as evening_progress_percent

from public.routine_logs rl
group by rl.user_id, rl.routine_date;

comment on view public.v_routine_daily_progress is
'Daily combined and per-session progress calculated from routine_logs.';

-- ------------------------------------------------------------
-- 15. VIEW: PRODUCT EXPIRY STATUS (WIB date)
-- Green: >90 days, Yellow: 16-90, Red: 0-15, Expired: <0,
-- Unknown: expires_at is NULL
-- ------------------------------------------------------------

create or replace view public.v_products_expiry
with (security_invoker = true)
as
select
    p.id,
    p.user_id,
    p.name,
    p.brand,
    p.category,
    p.photo_path,
    p.opened_at,
    p.expires_at,
    (p.expires_at - public.rvpa_local_today())::integer as days_left,

    case
        when p.expires_at is null then 'unknown'
        when p.expires_at < public.rvpa_local_today() then 'expired'
        when (p.expires_at - public.rvpa_local_today()) <= 15 then 'red'
        when (p.expires_at - public.rvpa_local_today()) <= 90 then 'yellow'
        else 'green'
    end as expiry_status

from public.products p
where p.deleted_at is null;

comment on view public.v_products_expiry is
'Active products with days_left and expiry status, counted from the WIB date.';

-- ------------------------------------------------------------
-- 16. INDEXES
-- ------------------------------------------------------------

create index if not exists products_user_active_expiry_idx
    on public.products (user_id, expires_at)
    where deleted_at is null;

create index if not exists routine_schedules_user_active_idx
    on public.routine_schedules (user_id, is_active, session);

create index if not exists routine_schedules_product_idx
    on public.routine_schedules (product_id);

create index if not exists routine_logs_user_date_session_idx
    on public.routine_logs (user_id, routine_date, session);

create index if not exists diary_entries_user_date_idx
    on public.diary_entries (user_id, entry_date desc);

create index if not exists reminders_user_active_idx
    on public.reminders (user_id, is_active);

create index if not exists scan_results_user_scanned_at_idx
    on public.scan_results (user_id, scanned_at desc);

-- ------------------------------------------------------------
-- 17. ENABLE ROW LEVEL SECURITY
-- ------------------------------------------------------------

alter table public.profiles enable row level security;
alter table public.products enable row level security;
alter table public.routine_schedules enable row level security;
alter table public.routine_logs enable row level security;
alter table public.diary_entries enable row level security;
alter table public.reminders enable row level security;
alter table public.scan_results enable row level security;

-- ------------------------------------------------------------
-- 18. RLS POLICIES
-- ------------------------------------------------------------

-- PROFILES: users can read and update only their own profile.
drop policy if exists profiles_select_own on public.profiles;
create policy profiles_select_own
on public.profiles for select
to authenticated
using (id = (select auth.uid()));

drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own
on public.profiles for update
to authenticated
using (id = (select auth.uid()))
with check (id = (select auth.uid()));

-- PRODUCTS: client may hard-delete its own products.
drop policy if exists products_select_own on public.products;
create policy products_select_own
on public.products for select
to authenticated
using (user_id = (select auth.uid()));

drop policy if exists products_insert_own on public.products;
create policy products_insert_own
on public.products for insert
to authenticated
with check (user_id = (select auth.uid()));

drop policy if exists products_update_own on public.products;
create policy products_update_own
on public.products for update
to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

drop policy if exists products_delete_own on public.products;
create policy products_delete_own
on public.products for delete
to authenticated
using (user_id = (select auth.uid()));

-- ROUTINE SCHEDULES
drop policy if exists routine_schedules_select_own on public.routine_schedules;
create policy routine_schedules_select_own
on public.routine_schedules for select
to authenticated
using (user_id = (select auth.uid()));

drop policy if exists routine_schedules_insert_own on public.routine_schedules;
create policy routine_schedules_insert_own
on public.routine_schedules for insert
to authenticated
with check (user_id = (select auth.uid()));

drop policy if exists routine_schedules_update_own on public.routine_schedules;
create policy routine_schedules_update_own
on public.routine_schedules for update
to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

drop policy if exists routine_schedules_delete_own on public.routine_schedules;
create policy routine_schedules_delete_own
on public.routine_schedules for delete
to authenticated
using (user_id = (select auth.uid()));

-- ROUTINE LOGS: preserve history; no client DELETE policy.
drop policy if exists routine_logs_select_own on public.routine_logs;
create policy routine_logs_select_own
on public.routine_logs for select
to authenticated
using (user_id = (select auth.uid()));

drop policy if exists routine_logs_insert_own on public.routine_logs;
create policy routine_logs_insert_own
on public.routine_logs for insert
to authenticated
with check (user_id = (select auth.uid()));

drop policy if exists routine_logs_update_own on public.routine_logs;
create policy routine_logs_update_own
on public.routine_logs for update
to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

-- DIARY: full CRUD for own entries.
drop policy if exists diary_entries_select_own on public.diary_entries;
create policy diary_entries_select_own
on public.diary_entries for select
to authenticated
using (user_id = (select auth.uid()));

drop policy if exists diary_entries_insert_own on public.diary_entries;
create policy diary_entries_insert_own
on public.diary_entries for insert
to authenticated
with check (user_id = (select auth.uid()));

drop policy if exists diary_entries_update_own on public.diary_entries;
create policy diary_entries_update_own
on public.diary_entries for update
to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

drop policy if exists diary_entries_delete_own on public.diary_entries;
create policy diary_entries_delete_own
on public.diary_entries for delete
to authenticated
using (user_id = (select auth.uid()));

-- REMINDERS: full CRUD for own reminder settings.
drop policy if exists reminders_select_own on public.reminders;
create policy reminders_select_own
on public.reminders for select
to authenticated
using (user_id = (select auth.uid()));

drop policy if exists reminders_insert_own on public.reminders;
create policy reminders_insert_own
on public.reminders for insert
to authenticated
with check (user_id = (select auth.uid()));

drop policy if exists reminders_update_own on public.reminders;
create policy reminders_update_own
on public.reminders for update
to authenticated
using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

drop policy if exists reminders_delete_own on public.reminders;
create policy reminders_delete_own
on public.reminders for delete
to authenticated
using (user_id = (select auth.uid()));

-- SCAN RESULTS: create/read/delete only; saved result is immutable.
drop policy if exists scan_results_select_own on public.scan_results;
create policy scan_results_select_own
on public.scan_results for select
to authenticated
using (user_id = (select auth.uid()));

drop policy if exists scan_results_insert_own on public.scan_results;
create policy scan_results_insert_own
on public.scan_results for insert
to authenticated
with check (user_id = (select auth.uid()));

drop policy if exists scan_results_delete_own on public.scan_results;
create policy scan_results_delete_own
on public.scan_results for delete
to authenticated
using (user_id = (select auth.uid()));

-- ------------------------------------------------------------
-- 19. GRANTS (RLS policies still apply)
-- ------------------------------------------------------------

grant usage on schema public to authenticated;

grant select, update on public.profiles to authenticated;
grant select, insert, update, delete on public.products to authenticated;
grant select, insert, update, delete on public.routine_schedules to authenticated;
grant select, insert, update on public.routine_logs to authenticated;
grant select, insert, update, delete on public.diary_entries to authenticated;
grant select, insert, update, delete on public.reminders to authenticated;
grant select, insert, delete on public.scan_results to authenticated;

grant select on public.v_routine_daily_progress to authenticated;
grant select on public.v_products_expiry to authenticated;

grant execute on function public.rvpa_local_today() to authenticated;
grant execute on function public.rvpa_ensure_daily_routine_logs(date)
    to authenticated;

-- ------------------------------------------------------------
-- 20. PRIVATE STORAGE BUCKETS
-- Object path convention:
--   rvpa-avatars/<auth-user-uuid>/<filename>
--   rvpa-product-images/<auth-user-uuid>/<filename>
-- ------------------------------------------------------------

insert into storage.buckets (
    id, name, public, file_size_limit, allowed_mime_types
)
values
(
    'rvpa-avatars',
    'rvpa-avatars',
    false,
    5242880,
    array['image/jpeg', 'image/png', 'image/webp']
),
(
    'rvpa-product-images',
    'rvpa-product-images',
    false,
    10485760,
    array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set
    public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

-- AVATARS
drop policy if exists avatars_select_own_folder on storage.objects;
create policy avatars_select_own_folder
on storage.objects for select
to authenticated
using (
    bucket_id = 'rvpa-avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists avatars_insert_own_folder on storage.objects;
create policy avatars_insert_own_folder
on storage.objects for insert
to authenticated
with check (
    bucket_id = 'rvpa-avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists avatars_update_own_folder on storage.objects;
create policy avatars_update_own_folder
on storage.objects for update
to authenticated
using (
    bucket_id = 'rvpa-avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
)
with check (
    bucket_id = 'rvpa-avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists avatars_delete_own_folder on storage.objects;
create policy avatars_delete_own_folder
on storage.objects for delete
to authenticated
using (
    bucket_id = 'rvpa-avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
);

-- PRODUCT IMAGES
drop policy if exists product_images_select_own_folder on storage.objects;
create policy product_images_select_own_folder
on storage.objects for select
to authenticated
using (
    bucket_id = 'rvpa-product-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists product_images_insert_own_folder on storage.objects;
create policy product_images_insert_own_folder
on storage.objects for insert
to authenticated
with check (
    bucket_id = 'rvpa-product-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists product_images_update_own_folder on storage.objects;
create policy product_images_update_own_folder
on storage.objects for update
to authenticated
using (
    bucket_id = 'rvpa-product-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
)
with check (
    bucket_id = 'rvpa-product-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists product_images_delete_own_folder on storage.objects;
create policy product_images_delete_own_folder
on storage.objects for delete
to authenticated
using (
    bucket_id = 'rvpa-product-images'
    and (storage.foldername(name))[1] = (select auth.uid())::text
);

commit;

-- ============================================================
-- END OF RVPA SCHEMA v1.2
--
-- Quick checks after execution:
--   select table_name from information_schema.tables
--   where table_schema = 'public' order by table_name;
--   select public.rvpa_local_today();
--   select * from public.v_products_expiry;
--   select * from public.v_routine_daily_progress;
--
-- Test the routine generator while logged in (from the app):
--   select public.rvpa_ensure_daily_routine_logs();
-- ============================================================
