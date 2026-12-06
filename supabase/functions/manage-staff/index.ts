// Staff account management for the "Tài khoản quản trị" section (master only).
// Actions: create (new account or grant a role to an existing one), set_role,
// remove (revokes staff rights, keeps the auth account), reset_password.
// Runs with the service role; the caller must be a master (checked here).
import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const ROLES = ["master", "admin", "viewer"];

function reply(status: number, body: unknown) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply(405, { error: "method_not_allowed" });

  const svc = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: who } = await svc.auth.getUser(jwt);
  if (!who?.user) return reply(401, { error: "not_authenticated" });
  const { data: me } = await svc.from("admins").select("role").eq("user_id", who.user.id).maybeSingle();
  if (me?.role !== "master") return reply(403, { error: "not_master" });

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return reply(400, { error: "bad_request" });
  }
  const action = String(body.action ?? "");
  const role = String(body.role ?? "");
  const userId = String(body.user_id ?? "");

  // Maps a Postgres error (e.g. the last-master trigger) to a short code.
  const dbError = (e: { message?: string } | null) =>
    reply(400, { error: e?.message?.includes("last_master") ? "last_master" : "db_error" });

  switch (action) {
    case "create": {
      const email = String(body.email ?? "").trim().toLowerCase();
      const password = String(body.password ?? "");
      if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return reply(400, { error: "invalid_email" });
      if (!ROLES.includes(role)) return reply(400, { error: "invalid_role" });
      let { data: existing } = await svc.rpc("auth_user_id_by_email", { p_email: email });
      let created = false;
      if (!existing) {
        if (password.length < 8) return reply(400, { error: "weak_password" });
        const { data, error } = await svc.auth.admin.createUser({ email, password, email_confirm: true });
        if (error || !data.user) return reply(400, { error: error?.code === "weak_password" ? "weak_password" : "create_failed" });
        existing = data.user.id;
        created = true;
      }
      const { error } = await svc.from("admins").upsert({ user_id: existing, role }, { onConflict: "user_id" });
      if (error) return dbError(error);
      return reply(200, { user_id: existing, created });
    }
    case "set_role": {
      if (!ROLES.includes(role)) return reply(400, { error: "invalid_role" });
      const { data, error } = await svc.from("admins").update({ role }).eq("user_id", userId).select("user_id");
      if (error) return dbError(error);
      if (!data?.length) return reply(404, { error: "not_found" });
      return reply(200, { ok: true });
    }
    case "remove": {
      if (userId === who.user.id) return reply(400, { error: "cannot_remove_self" });
      const { error } = await svc.from("admins").delete().eq("user_id", userId);
      if (error) return dbError(error);
      return reply(200, { ok: true });
    }
    case "reset_password": {
      const password = String(body.password ?? "");
      if (password.length < 8) return reply(400, { error: "weak_password" });
      const { data: staff } = await svc.from("admins").select("user_id").eq("user_id", userId).maybeSingle();
      if (!staff) return reply(404, { error: "not_found" });
      const { error } = await svc.auth.admin.updateUserById(userId, { password });
      if (error) return reply(400, { error: error.code === "weak_password" ? "weak_password" : "update_failed" });
      return reply(200, { ok: true });
    }
    default:
      return reply(400, { error: "unknown_action" });
  }
});
