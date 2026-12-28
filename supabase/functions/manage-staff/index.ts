// Account management for masters ("Tài khoản quản trị" and "Câu lạc bộ & HLV").
// Actions:
//   create          new staff account (login = username or email) or grant a role to an existing one
//   set_role        change a staff role (master / chu_tich / bch / ke_toan / truyen_thong / thu_ky_giai / tong_thu_ky)
//   update          change the Zalo number and the tournament a thư ký giải is bound to
//   remove          revoke staff rights (username-only accounts are deleted, they have no other use)
//   reset_password  set a new password for a staff or club account (passwords are never stored or shown later)
// create / set_role / update also take an optional Zalo number (business Zalo notices) and,
// for thu_ky_giai, the one tournament the account works on (removed 7 days after it ends).
// Runs with the service role; the caller must be a master (checked here). The one exception:
// a thư ký giải may reset_password of a tournament-only account bound to their tournament,
// which SQL can_manage_tournament_account() decides, asked as the caller.
import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const ROLES = ["master", "chu_tich", "bch", "ke_toan", "truyen_thong", "thu_ky_giai", "tong_thu_ky"];
// As the site names them (StaffRole.label), for the audit log.
const ROLE_LABELS: Record<string, string> = {
  master: "Admin Liên đoàn",
  chu_tich: "Chủ tịch liên đoàn",
  bch: "Ban chấp hành",
  ke_toan: "Văn phòng Liên đoàn",
  truyen_thong: "Truyền thông",
  thu_ky_giai: "Thư ký giải",
  tong_thu_ky: "Tổng thư ký",
};
// Accounts created with a plain username sign in as <username>@USERNAME_DOMAIN (never emailed).
const USERNAME_DOMAIN = "karatelamdong.test";

function reply(status: number, body: unknown) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
}

// Staff row for a role: masters keep role 'master'; the president (Chủ tịch liên đoàn) is a
// flag; other duties are stored next to the legacy 'viewer' role.
function staffRow(role: string) {
  if (role === "master") return { role: "master", duty: null, president: false };
  if (role === "chu_tich") return { role: "viewer", duty: null, president: true };
  return { role: "viewer", duty: role, president: false };
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// Optional fields of a staff row present in [body]: undefined = not sent, "invalid" = refused.
function extraFields(body: Record<string, unknown>, role: string | null): Record<string, unknown> | "invalid" {
  const out: Record<string, unknown> = {};
  if ("zalo" in body) {
    const zalo = String(body.zalo ?? "").trim();
    if (zalo && !/^[0-9+ .()-]{6,30}$/.test(zalo)) return "invalid";
    out.zalo = zalo || null;
  }
  if ("tournament_id" in body) {
    const id = String(body.tournament_id ?? "").trim();
    if (id && !UUID.test(id)) return "invalid";
    out.tournament_id = id && (role === null || role === "thu_ky_giai") ? id : null;
  }
  return out;
}

function loginToEmail(login: string): string | null {
  const v = login.trim().toLowerCase();
  if (v.includes("@")) return /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(v) ? v : null;
  return /^[a-z0-9][a-z0-9._-]{2,31}$/.test(v) ? `${v}@${USERNAME_DOMAIN}` : null;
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

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return reply(400, { error: "bad_request" });
  }
  const action = String(body.action ?? "");
  const role = String(body.role ?? "");
  const userId = String(body.user_id ?? "");

  if (me?.role !== "master") {
    if (action !== "reset_password" || !UUID.test(userId)) return reply(403, { error: "not_master" });
    const asCaller = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, {
      auth: { persistSession: false, autoRefreshToken: false },
      global: { headers: { Authorization: `Bearer ${jwt}` } },
    });
    const { data: allowed, error } = await asCaller.rpc("can_manage_tournament_account", { p_user: userId });
    if (error || allowed !== true) return reply(403, { error: "not_allowed" });
  }

  // Maps a Postgres error (last-master / two-master triggers) to a short code.
  const dbError = (e: { message?: string } | null) => {
    const m = e?.message ?? "";
    return reply(400, { error: m.includes("last_master") ? "last_master" : m.includes("max_masters") ? "max_masters" : "db_error" });
  };

  // One line of "Nhật ký" (audit_log). Triggers cannot tell who acts through the service role, so it
  // is written here; a failed line never undoes the work.
  const audit = async (what: string, target: string | null | undefined, detail?: string) => {
    const { error } = await svc.rpc("write_audit", {
      p_actor: who.user!.id,
      p_action: what,
      p_target: target?.replace(`@${USERNAME_DOMAIN}`, "") ?? null,
      p_detail: detail ?? null,
    });
    if (error) console.error("write_audit", error.message);
  };
  const loginOf = async (id: string) => (await svc.auth.admin.getUserById(id)).data.user?.email;

  switch (action) {
    case "create": {
      const email = loginToEmail(String(body.login ?? body.email ?? ""));
      const password = String(body.password ?? "");
      if (!email) return reply(400, { error: "invalid_login" });
      if (!ROLES.includes(role)) return reply(400, { error: "invalid_role" });
      const extra = extraFields(body, role);
      if (extra === "invalid") return reply(400, { error: "invalid_field" });
      let { data: existing } = await svc.rpc("auth_user_id_by_email", { p_email: email });
      let created = false;
      if (!existing) {
        if (password.length < 8) return reply(400, { error: "weak_password" });
        const { data, error } = await svc.auth.admin.createUser({ email, password, email_confirm: true });
        if (error || !data.user) return reply(400, { error: error?.code === "weak_password" ? "weak_password" : "create_failed" });
        existing = data.user.id;
        created = true;
      } else {
        const { data: member } = await svc.from("club_members").select("user_id").eq("user_id", existing).maybeSingle();
        if (member) return reply(409, { error: "is_club_account" });
      }
      const { error } = await svc.from("admins").upsert({ user_id: existing, ...staffRow(role), ...extra }, { onConflict: "user_id" });
      if (error) {
        if (created) await svc.auth.admin.deleteUser(existing as string);
        return dbError(error);
      }
      await audit("Tạo tài khoản quản trị", email, `vai trò: ${ROLE_LABELS[role]}`);
      return reply(200, { user_id: existing, created, email });
    }
    case "set_role": {
      if (!ROLES.includes(role)) return reply(400, { error: "invalid_role" });
      if (userId === who.user.id && role !== "master") return reply(400, { error: "cannot_demote_self" });
      const extra = extraFields(body, role);
      if (extra === "invalid") return reply(400, { error: "invalid_field" });
      const { data: before } = await svc.from("admins").select("role, duty, president").eq("user_id", userId).maybeSingle();
      const { data, error } = await svc.from("admins").update({ ...staffRow(role), ...extra }).eq("user_id", userId).select("user_id");
      if (error) return dbError(error);
      if (!data?.length) return reply(404, { error: "not_found" });
      const old = before?.role === "master" ? "master" : before?.president ? "chu_tich" : String(before?.duty ?? "");
      await audit("Đổi vai trò quản trị", await loginOf(userId), `${ROLE_LABELS[old] ?? "không rõ"} sang ${ROLE_LABELS[role]}`);
      return reply(200, { ok: true });
    }
    case "update": {
      const extra = extraFields(body, null);
      if (extra === "invalid") return reply(400, { error: "invalid_field" });
      if (!Object.keys(extra).length) return reply(400, { error: "bad_request" });
      const { data, error } = await svc.from("admins").update(extra).eq("user_id", userId).select("user_id");
      if (error) return dbError(error);
      if (!data?.length) return reply(404, { error: "not_found" });
      return reply(200, { ok: true });
    }
    case "remove": {
      if (userId === who.user.id) return reply(400, { error: "cannot_remove_self" });
      const { error } = await svc.from("admins").delete().eq("user_id", userId);
      if (error) return dbError(error);
      const { data: user } = await svc.auth.admin.getUserById(userId);
      if (user?.user?.email?.endsWith(`@${USERNAME_DOMAIN}`)) await svc.auth.admin.deleteUser(userId);
      await audit("Xóa tài khoản quản trị", user?.user?.email);
      return reply(200, { ok: true });
    }
    case "reset_password": {
      const password = String(body.password ?? "");
      if (password.length < 8) return reply(400, { error: "weak_password" });
      const { data: staff } = await svc.from("admins").select("user_id").eq("user_id", userId).maybeSingle();
      const { data: member } = staff
        ? { data: null }
        : await svc.from("club_members").select("user_id").eq("user_id", userId).maybeSingle();
      if (!staff && !member) return reply(404, { error: "not_found" });
      const { error } = await svc.auth.admin.updateUserById(userId, { password });
      if (error) return reply(400, { error: error.code === "weak_password" ? "weak_password" : "update_failed" });
      await audit("Đặt lại mật khẩu", await loginOf(userId), staff ? "tài khoản quản trị" : "tài khoản câu lạc bộ");
      return reply(200, { ok: true });
    }
    default:
      return reply(400, { error: "unknown_action" });
  }
});
