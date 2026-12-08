// Public sign-up for club accounts: creates a confirmed account bound to the club whose
// current code the person provides (codes are issued by the federation in "Quản trị viên").
// - The club code allows up to three accounts: trưởng CLB, HLV and trợ giảng (one each).
// - The tournament-only code allows accounts that only use the "Giải đấu" page.
// The account signs in with a username (stored as <username>@USERNAME_DOMAIN, never emailed);
// the email, when given, is only kept for contact. No confirmation email is needed: the code
// is the proof of membership.
import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const POSITIONS = ["truong_clb", "hlv", "tro_giang"];
const USERNAME_DOMAIN = "karatelamdong.test";

function reply(status: number, body: unknown) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply(405, { error: "method_not_allowed" });

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return reply(400, { error: "bad_request" });
  }
  const username = String(body.username ?? "").trim().toLowerCase();
  const email = String(body.email ?? "").trim().toLowerCase();
  const password = String(body.password ?? "");
  const fullName = String(body.full_name ?? "").trim();
  const phone = String(body.phone ?? "").trim();
  const code = String(body.club_code ?? "").trim();
  const position = String(body.position ?? "").trim();

  // Older clients send only an email: it stays the login.
  if (username && !/^[a-z0-9][a-z0-9._-]{2,31}$/.test(username)) return reply(400, { error: "invalid_username" });
  if ((email || !username) && !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return reply(400, { error: "invalid_email" });
  if (email.length > 120) return reply(400, { error: "invalid_email" });
  const login = username ? `${username}@${USERNAME_DOMAIN}` : email;
  if (password.length < 8) return reply(400, { error: "weak_password" });
  if (fullName.length < 1 || fullName.length > 120) return reply(400, { error: "invalid_name" });
  if (phone.length > 30) return reply(400, { error: "invalid_phone" });
  if (code.length < 6) return reply(400, { error: "invalid_code" });

  const svc = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const now = new Date().toISOString();
  const { data: fullClub } = await svc
    .from("clubs").select("id, name").eq("access_code", code).gt("code_expires_at", now).maybeSingle();
  const { data: tournamentClub } = fullClub
    ? { data: null }
    : await svc.from("clubs").select("id, name").eq("tournament_code", code).gt("tournament_code_expires_at", now).maybeSingle();
  const club = fullClub ?? tournamentClub;
  if (!club) return reply(400, { error: "invalid_code" });
  const scope = fullClub ? "full" : "tournament";

  if (scope === "full") {
    if (!POSITIONS.includes(position)) return reply(400, { error: "invalid_position" });
    const { data: taken } = await svc
      .from("club_members").select("user_id")
      .eq("club_id", club.id).eq("position", position).eq("scope", "full").eq("active", true)
      .limit(1);
    if (taken?.length) return reply(409, { error: "position_taken" });
  }

  const { data: existing } = await svc.rpc("auth_user_id_by_email", { p_email: login });
  if (existing) return reply(409, { error: username ? "username_taken" : "email_exists" });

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
    club_id: club.id,
    full_name: fullName,
    phone: phone || null,
    contact_email: email || null,
    scope,
    position: scope === "full" ? position : null,
  });
  if (linkError) {
    await svc.auth.admin.deleteUser(created.user.id);
    return reply(400, { error: linkError.message?.includes("one_per_position") ? "position_taken" : "create_failed" });
  }
  return reply(200, { club_name: club.name, scope, login: username || email });
});
