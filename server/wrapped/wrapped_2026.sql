-- Zenime Wrapped 2026: rekap setahun per user.
-- Hanya MENAMBAH 1 fungsi baca. Tidak ada tabel / fungsi lama yang diubah.
-- Dipanggil HANYA lewat Edge Function `wibuplay-wrapped` (uid dari token Firebase),
-- karena riwayat nonton bisa privat. Grant hanya ke service_role.
--
-- Sumber data (yang memang tersedia di server):
--   user_watch_history : 1 baris per anime (episode terakhir), data sejak 27 Sep 2026.
--                        Episode & jam = PERKIRAAN: episode terakhir dianggap jumlah
--                        episode yang ditonton, jam = episode x durasi.
--   user_xp_monthly    : XP per bulan  -> bulan paling aktif.
--   user_xp            : level (rank dihitung di app dari level).
--   nobar_rooms/messages: sesi nobar & partner (anggota room dihapus saat keluar,
--                        jadi partner = host / pengirim chat di room yang sama).
--   affinities         : afinitas terkuat & jumlah ikatan.
--   chat_profiles      : nama, avatar, tanggal bergabung.

begin;

create or replace function public.wrapped_2026(p_uid text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public', 'pg_temp'
as $$
declare
  v_from constant timestamptz := '2026-01-01 00:00:00+07';
  v_to   constant timestamptz := '2027-01-01 00:00:00+07';
  v_me      jsonb;
  v_watch   jsonb;
  v_top     jsonb;
  v_months  jsonb;
  v_xp      jsonb;
  v_nobar   jsonb;
  v_aff     jsonb;
begin
  if p_uid is null or p_uid = '' then
    return null;
  end if;

  -- Profil & tanggal bergabung
  select jsonb_build_object(
           'uid', cp.firebase_uid,
           'username', cp.username,
           'avatar_url', cp.avatar_url,
           'joined_at', cp.created_at)
    into v_me
    from public.chat_profiles cp
   where cp.firebase_uid = p_uid
   limit 1;

  -- Nonton (perkiraan) + persentil di antara semua user
  with h as (
    select w.firebase_uid as uid,
           greatest(1, least(2000,
             case when w.episode_index ~ '^\s*\d{1,5}\s*$' then trim(w.episode_index)::int else 1 end)) as eps,
           case when w.duration_ms > 0 then least(w.duration_ms, 3 * 3600000) else 1440000 end as dur,
           greatest(0, w.progress_ms) as prog
      from public.user_watch_history w
     where w.last_updated >= v_from and w.last_updated < v_to
  ), per_user as (
    select uid,
           sum((eps - 1) * dur + least(prog, dur))::bigint as ms,
           sum(eps)::int as eps,
           count(*)::int as titles
      from h group by uid
  ), ranked as (
    select uid, ms, eps, titles,
           percent_rank() over (order by ms desc) as pr,
           count(*) over () as n
      from per_user
  )
  select jsonb_build_object(
           'hours', round(ms / 3600000.0, 1),
           'episodes', eps,
           'titles', titles,
           'top_percent', greatest(1, ceil(pr * 100))::int,
           'users', n)
    into v_watch
    from ranked where uid = p_uid;

  -- Top 5 anime (episode terjauh)
  select coalesce(jsonb_agg(t order by t.eps desc, t.last_updated desc), '[]'::jsonb)
    into v_top
    from (
      select w.anime_id, w.anime_title, w.poster_url, w.last_updated,
             greatest(1, least(2000,
               case when w.episode_index ~ '^\s*\d{1,5}\s*$' then trim(w.episode_index)::int else 1 end)) as eps,
             case when w.duration_ms > 0 then least(w.duration_ms, 3 * 3600000) else 1440000 end as dur_ms
        from public.user_watch_history w
       where w.firebase_uid = p_uid
         and w.last_updated >= v_from and w.last_updated < v_to
       order by eps desc, w.last_updated desc
       limit 5
    ) t;

  -- XP per bulan (bulan paling aktif dipilih di app)
  select coalesce(jsonb_agg(jsonb_build_object('period', m.period, 'xp', m.xp) order by m.period), '[]'::jsonb)
    into v_months
    from public.user_xp_monthly m
   where m.firebase_uid = p_uid and m.period like '2026%';

  select jsonb_build_object('level', x.level, 'total_xp', x.total_xp)
    into v_xp
    from public.user_xp x where x.firebase_uid = p_uid;

  -- Nobar: room yang user host-i atau user kirim chat di dalamnya
  with my_rooms as (
    select r.id from public.nobar_rooms r
     where r.created_at >= v_from and r.created_at < v_to
       and (r.host_uid = p_uid
            or exists (select 1 from public.nobar_messages m where m.room_id = r.id and m.firebase_uid = p_uid))
  ), people as (
    select r.id as room_id, r.host_uid as uid from public.nobar_rooms r join my_rooms mr on mr.id = r.id
    union
    select m.room_id, m.firebase_uid from public.nobar_messages m join my_rooms mr on mr.id = m.room_id
  ), partner as (
    select p.uid, count(distinct p.room_id) as rooms
      from people p where p.uid <> p_uid
     group by p.uid order by rooms desc limit 1
  ), fav_movie as (
    select r.movie_title, r.poster_url, count(*) as c
      from public.nobar_rooms r join my_rooms mr on mr.id = r.id
     where r.movie_title is not null
     group by r.movie_title, r.poster_url order by c desc limit 1
  )
  select jsonb_build_object(
           'sessions', (select count(*) from my_rooms),
           'messages', (select count(*) from public.nobar_messages m
                         where m.firebase_uid = p_uid and m.created_at >= v_from and m.created_at < v_to),
           'top_movie', (select movie_title from fav_movie),
           'partner', (select jsonb_build_object('uid', pt.uid, 'rooms', pt.rooms,
                                                 'username', cp.username, 'avatar_url', cp.avatar_url)
                         from partner pt left join public.chat_profiles cp on cp.firebase_uid = pt.uid))
    into v_nobar;

  -- Afinitas terkuat
  select jsonb_build_object(
           'count', (select count(*) from public.affinities a2 where p_uid in (a2.user_a, a2.user_b)),
           'best', (
             select jsonb_build_object(
                      'type', a.type, 'level', a.level, 'points', a.points, 'since', a.created_at,
                      'uid', o.uid, 'username', cp.username, 'avatar_url', cp.avatar_url)
               from public.affinities a
               cross join lateral (select case when a.user_a = p_uid then a.user_b else a.user_a end as uid) o
               left join public.chat_profiles cp on cp.firebase_uid = o.uid
              where p_uid in (a.user_a, a.user_b)
              order by a.points desc, a.created_at
              limit 1))
    into v_aff;

  return jsonb_build_object(
    'year', 2026,
    'me', v_me,
    'watch', coalesce(v_watch, jsonb_build_object('hours', 0, 'episodes', 0, 'titles', 0, 'top_percent', 100, 'users', 0)),
    'top_anime', v_top,
    'months', v_months,
    'xp', v_xp,
    'nobar', v_nobar,
    'affinity', v_aff,
    'data_since', '2026-09-27');
end;
$$;

revoke all on function public.wrapped_2026(text) from public, anon, authenticated;
grant execute on function public.wrapped_2026(text) to service_role;

commit;
