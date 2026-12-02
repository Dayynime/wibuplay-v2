-- Leaderboard Afinitas: pasangan dengan poin afinitas tertinggi.
-- Hanya MENAMBAH 1 fungsi baca (tidak mengubah tabel / fungsi lain).
-- Dibaca app lewat PostgREST: POST rest/v1/rpc/affinity_leaderboard
--   body: {"p_type": null | "soulmate" | ..., "p_limit": 50}
-- Yang dikirim hanya data publik: nama, avatar, jenis, peran, poin, level, sejak.
-- Akun yang dibanned tidak ikut.

begin;

create or replace function public.affinity_leaderboard(p_type text default null, p_limit int default 50)
returns jsonb
language sql
stable
security definer
set search_path to 'public', 'pg_temp'
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', f.id,
           'type', f.type,
           'points', f.points,
           'level', f.level,
           'since', f.created_at,
           'a', jsonb_build_object('uid', f.user_a, 'username', pa.username, 'avatar_url', pa.avatar_url, 'role', f.role_a),
           'b', jsonb_build_object('uid', f.user_b, 'username', pb.username, 'avatar_url', pb.avatar_url, 'role', f.role_b)
         ) order by f.points desc, f.created_at), '[]'::jsonb)
    from (
      select a.*
        from public.affinities a
       where a.points > 0
         and (p_type is null or a.type = p_type)
         and not exists (select 1 from public.banned_accounts b
                          where b.firebase_uid in (a.user_a, a.user_b))
       order by a.points desc, a.created_at
       limit least(greatest(coalesce(p_limit, 50), 1), 100)
    ) f
    left join public.chat_profiles pa on pa.firebase_uid = f.user_a
    left join public.chat_profiles pb on pb.firebase_uid = f.user_b;
$$;

revoke all on function public.affinity_leaderboard(text, int) from public;
grant execute on function public.affinity_leaderboard(text, int) to anon, authenticated, service_role;

commit;
notify pgrst, 'reload schema';
