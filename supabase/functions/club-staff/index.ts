// HLV and trợ giảng accounts a Trưởng CLB creates for its clubs (request of 2026-12-12: one HLV
// and one trợ giảng per club; club codes no longer make accounts).
// Actions:
//   create          { club_id, position: "hlv" | "tro_giang", username, password, full_name, phone }
//   reset_password  { user_id, password }   (passwords are never stored or shown later)
//   remove          { user_id }             (deletes the account: the username becomes free)
// Runs with the service role; the rights come from SQL, asked as the caller:
// can_manage_club_staff(club) for create, can_manage_club_staff_account(user) for the others.
// The new account fills its own profile at its first sign-in (the app asks for it).
import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
// Accounts sign in as <username>@USERNAME_DOMAIN (never emailed).
const USERNAME_DOMAIN = "karatelamdong.test";
const POSITIONS = ["hlv", "tro_giang"];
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

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return reply(400, { error: "bad_request" });
  }
  const action = String(body.action ?? "");
  const password = String(body.password ?? "");

  if (action === "create") {
    const clubId = String(body.club_id ?? "").trim();
    const position = String(body.position ?? "").trim();
    const username = String(body.username ?? "").trim().toLowerCase();
    const fullName = String(body.full_name ?? "").trim().replace(/\s+/g, " ");
    const phone = String(body.phone ?? "").trim();
    if (!UUID.test(clubId)) return reply(400, { error: "club_not_yours" });
    if (!POSITIONS.includes(position)) return reply(400, { error: "invalid_position" });
    if (!/^[a-z0-9][a-z0-9._-]{2,31}$/.test(username)) return reply(400, { error: "invalid_username" });
    if (password.length < 8) return reply(400, { error: "weak_password" });
    if (fullName.length < 1 || fullName.length > 120) return reply(400, { error: "invalid_name" });
    const phoneDigits = phone.replace(/\D/g, "").length;
    if (phone.length > 30 || phoneDigits < 8 || phoneDigits > 12) return reply(400, { error: "invalid_phone" });

    const { data: allowed, error: rightsError } = await asCaller.rpc("can_manage_club_staff", { p_club: clubId });
    if (rightsError || allowed !== true) return reply(403, { error: "club_not_yours" });

    const { data: taken } = await svc
      .from("club_members").select("user_id")
      .eq("club_id", clubId).eq("position", position).eq("scope", "full").eq("active", true).limit(1);
    if (taken?.length) return reply(409, { error: "position_taken" });

    const login = `${username}@${USERNAME_DOMAIN}`;
    const { data: existing } = await svc.rpc("auth_user_id_by_email", { p_email: login });
    if (existing) return reply(409, { error: "username_taken" });

    const { data: created, error } = await svc.auth.admin.createUser({
      email: login,
      password,
      email_confirm: true,
      user_metadata: { full_name: fullName, role: "coach" },
    });
    if (error || !created.user) {
      return reply(400, { error: error?.code === "weak_password" ? "weak_password" : "create_failed" });
    }
    const { error: linkError } = await svc.from("club_members").insert({
      user_id: created.user.id,
      club_id: clubId,
      full_name: fullName,
      phone,
      scope: "full",
      position,
    });
    if (linkError) {
      await svc.auth.admin.deleteUser(created.user.id);
      return reply(400, { error: linkError.message?.includes("one_per_position") ? "position_taken" : "create_failed" });
    }
    return reply(200, { user_id: created.user.id, login: username });
  }

  if (action === "reset_password" || action === "remove") {
    const userId = String(body.user_id ?? "").trim();
    if (!UUID.test(userId)) return reply(400, { error: "not_found" });
    const { data: allowed, error: rightsError } = await asCaller.rpc("can_manage_club_staff_account", { p_user: userId });
    if (rightsError || allowed !== true) return reply(403, { error: "not_club_staff" });
    if (action === "reset_password") {
      if (password.length < 8) return reply(400, { error: "weak_password" });
      const { error } = await svc.auth.admin.updateUserById(userId, { password });
      if (error) return reply(400, { error: error.code === "weak_password" ? "weak_password" : "create_failed" });
      return reply(200, { ok: true });
    }
    // The account was made for the club only: deleting it also drops its club link and profile,
    // so its profile files go first.
    const folder = `profiles/${userId}`;
    const { data: files } = await svc.storage.from("documents").list(folder, { limit: 100 });
    if (files?.length) await svc.storage.from("documents").remove(files.map((f) => `${folder}/${f.name}`));
    const { error } = await svc.auth.admin.deleteUser(userId);
    if (error) return reply(400, { error: "create_failed" });
    return reply(200, { ok: true });
  }

  return reply(400, { error: "bad_request" });
});
