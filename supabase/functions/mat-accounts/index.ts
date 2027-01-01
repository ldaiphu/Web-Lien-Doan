// "Thư ký sàn" accounts: one per mat of a tournament, made by those who manage it (the user,
// 2027-01-01: the thư ký giải makes them with the mats of "Lịch thi đấu").
// Actions:
//   create          { tournament_id, mat, password }  → { user_id, login }
//   reset_password  { user_id, password }   (passwords are never stored or shown later)
//   remove          { user_id }             (deletes the account: its login becomes free)
// Runs with the service role; the right comes from SQL, asked as the caller:
// can_manage_tournament(tournament). The login is san<mat>-<first 6 characters of the
// tournament id>, so two tournaments never share one. What the account may do is in
// 20270102090000_mat_secretaries.sql.
import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
// Accounts sign in as <username>@USERNAME_DOMAIN (never emailed).
const USERNAME_DOMAIN = "karatelamdong.test";
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function reply(status: number, body: unknown) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply(405, { error: "method_not_allowed" });

  const url = Deno.env.get("SUPABASE_URL")!;
  const svc = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: who } = await svc.auth.getUser(jwt);
  if (!who?.user) return reply(401, { error: "not_authenticated" });
  // The caller's own rights, as SQL sees them.
  const asCaller = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: `Bearer ${jwt}` } },
  });
  const manages = async (tournamentId: string) => {
    const { data, error } = await asCaller.rpc("can_manage_tournament", { p_tournament: tournamentId });
    return !error && data === true;
  };

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return reply(400, { error: "bad_request" });
  }
  const action = String(body.action ?? "");
  const password = String(body.password ?? "");

  if (action === "create") {
    const tournamentId = String(body.tournament_id ?? "").trim();
    const mat = Number(body.mat);
    if (!UUID.test(tournamentId) || !(await manages(tournamentId))) return reply(403, { error: "not_allowed" });
    if (!Number.isInteger(mat) || mat < 1 || mat > 12) return reply(400, { error: "invalid_mat" });
    if (password.length < 8) return reply(400, { error: "weak_password" });

    const { data: taken } = await svc
      .from("tournament_mat_accounts").select("user_id").eq("tournament_id", tournamentId).eq("mat", mat).limit(1);
    if (taken?.length) return reply(409, { error: "mat_taken" });

    const username = `san${mat}-${tournamentId.slice(0, 6).toLowerCase()}`;
    const login = `${username}@${USERNAME_DOMAIN}`;
    const { data: existing } = await svc.rpc("auth_user_id_by_email", { p_email: login });
    if (existing) return reply(409, { error: "mat_taken" });

    const { data: created, error } = await svc.auth.admin.createUser({
      email: login,
      password,
      email_confirm: true,
      user_metadata: { full_name: `Thư ký sàn ${mat}`, role: "mat" },
    });
    if (error || !created.user) {
      return reply(400, { error: error?.code === "weak_password" ? "weak_password" : "create_failed" });
    }
    const { error: linkError } = await svc.from("tournament_mat_accounts").insert({
      user_id: created.user.id,
      tournament_id: tournamentId,
      mat,
      login: username,
      created_by: who.user.id,
    });
    if (linkError) {
      await svc.auth.admin.deleteUser(created.user.id);
      return reply(400, { error: "create_failed" });
    }
    return reply(200, { user_id: created.user.id, login: username });
  }

  if (action === "reset_password" || action === "remove") {
    const userId = String(body.user_id ?? "").trim();
    if (!UUID.test(userId)) return reply(400, { error: "not_found" });
    const { data: row } = await svc.from("tournament_mat_accounts").select("tournament_id").eq("user_id", userId).maybeSingle();
    if (!row) return reply(404, { error: "not_found" });
    if (!(await manages(row.tournament_id))) return reply(403, { error: "not_allowed" });
    if (action === "reset_password") {
      if (password.length < 8) return reply(400, { error: "weak_password" });
      const { error } = await svc.auth.admin.updateUserById(userId, { password });
      if (error) return reply(400, { error: error.code === "weak_password" ? "weak_password" : "create_failed" });
      return reply(200, { ok: true });
    }
    const { error } = await svc.auth.admin.deleteUser(userId);
    if (error) return reply(400, { error: "create_failed" });
    return reply(200, { ok: true });
  }

  return reply(400, { error: "bad_request" });
});
