-- Leaderboard XP harian & mingguan (tambahan dari leaderboard bulanan).
--
-- Cara kerja: setiap kali user_xp_monthly naik (dari fungsi XP nonton,
-- bonus XP Premium, dll -- apa pun yang memang masuk leaderboard bulanan),
-- trigger menambahkan SELISIH kenaikannya ke user_xp_daily & user_xp_weekly.
-- Fungsi pemberi XP tidak diubah sama sekali.
--
-- Periode (WIB / Asia/Jakarta):
--   harian  : 'YYYY-MM-DD'      (reset 00.00 WIB)
--   mingguan: 'IYYY-"W"IW'      (minggu ISO, mulai Senin 00.00 WIB)
-- App membaca view xp_leaderboard_daily / xp_leaderboard_weekly, yang sudah
-- memfilter periode berjalan di server.
--
-- Catatan: penurunan XP bulanan (koreksi admin) TIDAK mengurangi harian /
-- mingguan. Data mulai terisi sejak SQL ini dijalankan (tidak ada backfill,
-- karena tabel bulanan tidak menyimpan rincian per hari).

begin;

create table if not exists public.user_xp_daily (
  period       text   not null,
  firebase_uid text   not null,
  xp           bigint not null default 0,
  primary key (period, firebase_uid)
);

create table if not exists public.user_xp_weekly (
  period       text   not null,
  firebase_uid text   not null,
  xp           bigint not null default 0,
  primary key (period, firebase_uid)
);

create index if not exists user_xp_daily_period_xp_idx  on public.user_xp_daily  (period, xp desc);
create index if not exists user_xp_weekly_period_xp_idx on public.user_xp_weekly (period, xp desc);

-- RLS sama seperti user_xp_monthly: semua boleh baca, tulis cuma lewat trigger.
alter table public.user_xp_daily  enable row level security;
alter table public.user_xp_weekly enable row level security;

drop policy if exists "public read" on public.user_xp_daily;
create policy "public read" on public.user_xp_daily for select using (true);
drop policy if exists "public read" on public.user_xp_weekly;
create policy "public read" on public.user_xp_weekly for select using (true);

revoke insert, update, delete, truncate on public.user_xp_daily  from public, anon, authenticated;
revoke insert, update, delete, truncate on public.user_xp_weekly from public, anon, authenticated;
grant select on public.user_xp_daily  to anon, authenticated;
grant select on public.user_xp_weekly to anon, authenticated;

create or replace function public.xp_monthly_fanout()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  delta   bigint;
  now_wib timestamp := now() at time zone 'Asia/Jakarta';
  d       text := to_char(now_wib, 'YYYY-MM-DD');
  w       text := to_char(now_wib, 'IYYY-"W"IW');
begin
  if tg_op = 'INSERT' then
    delta := coalesce(new.xp, 0);
  else
    delta := coalesce(new.xp, 0) - coalesce(old.xp, 0);
  end if;

  if delta <= 0 then
    return new;
  end if;

  insert into public.user_xp_daily (period, firebase_uid, xp)
  values (d, new.firebase_uid, delta)
  on conflict (period, firebase_uid) do update set xp = public.user_xp_daily.xp + excluded.xp;

  insert into public.user_xp_weekly (period, firebase_uid, xp)
  values (w, new.firebase_uid, delta)
  on conflict (period, firebase_uid) do update set xp = public.user_xp_weekly.xp + excluded.xp;

  return new;
end;
$$;

revoke execute on function public.xp_monthly_fanout() from public, anon, authenticated;

drop trigger if exists xp_monthly_fanout on public.user_xp_monthly;
create trigger xp_monthly_fanout
after insert or update of xp on public.user_xp_monthly
for each row execute function public.xp_monthly_fanout();

-- View periode berjalan (dipakai app).
create or replace view public.xp_leaderboard_daily
with (security_invoker = on) as
  select firebase_uid, xp
  from public.user_xp_daily
  where period = to_char(now() at time zone 'Asia/Jakarta', 'YYYY-MM-DD');

create or replace view public.xp_leaderboard_weekly
with (security_invoker = on) as
  select firebase_uid, xp
  from public.user_xp_weekly
  where period = to_char(now() at time zone 'Asia/Jakarta', 'IYYY-"W"IW');

grant select on public.xp_leaderboard_daily  to anon, authenticated;
grant select on public.xp_leaderboard_weekly to anon, authenticated;

commit;

-- PostgREST perlu tahu ada view baru.
notify pgrst, 'reload schema';
