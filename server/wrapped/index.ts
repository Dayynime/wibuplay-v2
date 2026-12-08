// Edge Function: wibuplay-wrapped
// Zenime Wrapped 2026: rekap setahun milik user yang login.
// Aksi:
//   get -> data rekap (lihat public.wrapped_2026)
// UID diambil dari Firebase ID Token (_shared/wp.ts), BUKAN dari body,
// jadi user hanya bisa melihat rekap miliknya sendiri.
// Deploy dengan "Verify JWT" OFF (token yang dipakai token Firebase).
import { db, HttpError, json, readJson, rpcFail, serve, verifyUser } from "../_shared/wp.ts";

serve(async (req) => {
  const { uid } = await verifyUser(req);
  const body = await readJson(req);

  switch (body.action ?? "get") {
    case "get": {
      const { data, error } = await db.rpc("wrapped_2026", { p_uid: uid });
      if (error) rpcFail(error);
      return json({ success: true, ...((data ?? {}) as object) });
    }
    default:
      throw new HttpError(400, "Aksi tidak dikenal");
  }
});
