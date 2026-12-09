// Public sign-up for club accounts: creates a confirmed account bound to the club whose
// current code the person provides (codes are issued by the federation in "Quản trị viên").
// - The club code allows up to three accounts: trưởng CLB, HLV and trợ giảng (one each).
// - The tournament-only code allows accounts that only use the "Giải đấu" page.
// - Without a code, a unit signs up for one tournament that is open for registration: it gets
//   a guest unit of its own (not listed in the club directory). Tournament-only accounts are
//   bound to their tournament and removed 7 days after it ends.
// The account signs in with a username (stored as <username>@USERNAME_DOMAIN, never emailed);
// the email, when given, is only kept for contact. No confirmation email is needed: the code
// (or, for a guest unit, the open tournament) is the proof of membership.
// A Trưởng CLB may head several clubs (club_head_links): the club of the code is approved at
// once; the app then sends the other clubs, which wait for a master or the accountant.
import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const POSITIONS = ["truong_clb", "hlv", "tro_giang"];
const USERNAME_DOMAIN = "karatelamdong.test";
// Guest units one tournament accepts (a guard against mass sign-ups).
const MAX_GUEST_UNITS = 300;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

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
  const tournamentId = String(body.tournament_id ?? "").trim();
  const unitName = String(body.unit_name ?? "").trim().replace(/\s+/g, " ");

  // Older clients send only an email: it stays the login.
  if (username && !/^[a-z0-9][a-z0-9._-]{2,31}$/.test(username)) return reply(400, { error: "invalid_username" });
  if ((email || !username) && !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return reply(400, { error: "invalid_email" });
  if (email.length > 120) return reply(400, { error: "invalid_email" });
  const login = username ? `${username}@${USERNAME_DOMAIN}` : email;
  if (password.length < 8) return reply(400, { error: "weak_password" });
  if (fullName.length < 1 || fullName.length > 120) return reply(400, { error: "invalid_name" });
  // Every account leaves a phone number (brief "điều chỉnh lần 5"): 8–12 digits, as the app checks.
  const phoneDigits = phone.replace(/\D/g, "").length;
  if (phone.length > 30 || phoneDigits < 8 || phoneDigits > 12) return reply(400, { error: "invalid_phone" });
  if (code && code.length < 6) return reply(400, { error: "invalid_code" });
  if (tournamentId && !UUID.test(tournamentId)) return reply(400, { error: "invalid_tournament" });
  if (!code && !tournamentId) return reply(400, { error: "invalid_code" });

  const svc = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const now = new Date().toISOString();
  // The tournament a tournament-only account is bound to: open for registration right now.
  let tournament: { id: string; name: string } | null = null;
  if (tournamentId) {
    const { data: t } = await svc
      .from("tournaments").select("id, name, registration_opens_at, registration_deadline")
      .eq("id", tournamentId).maybeSingle();
    const at = (v: string | null) => (v ? new Date(v).getTime() : null);
    const opens = at(t?.registration_opens_at ?? null), closes = at(t?.registration_deadline ?? null);
    const open = t && (opens === null || opens <= Date.now()) && (closes === null || closes >= Date.now());
    if (!open) return reply(400, { error: "tournament_closed" });
    tournament = { id: t.id, name: t.name };
  }

  let club: { id: string; name: string } | null = null;
  let scope = "tournament";
  let guest = false;
  if (code) {
    const { data: fullClub } = await svc
      .from("clubs").select("id, name").eq("access_code", code).gt("code_expires_at", now).maybeSingle();
    const { data: tournamentClub } = fullClub
      ? { data: null }
      : await svc.from("clubs").select("id, name").eq("tournament_code", code).gt("tournament_code_expires_at", now).maybeSingle();
    club = fullClub ?? tournamentClub;
    if (!club) return reply(400, { error: "invalid_code" });
    scope = fullClub ? "full" : "tournament";
  } else {
    // Guest unit: a name of its own, not one of the federation's clubs.
    if (!tournament) return reply(400, { error: "invalid_tournament" });
    if (unitName.length < 2 || unitName.length > 120) return reply(400, { error: "invalid_unit" });
    const key = unitName.toLowerCase();
    const { data: clubs } = await svc.from("clubs").select("name, guest, guest_tournament_id");
    const rows = clubs ?? [];
    if (rows.some((c) => !c.guest && c.name.trim().toLowerCase() === key)) return reply(409, { error: "unit_is_club" });
    if (rows.some((c) => c.guest && c.guest_tournament_id === tournament!.id && c.name.trim().toLowerCase() === key)) {
      return reply(409, { error: "unit_taken" });
    }
    if (rows.filter((c) => c.guest && c.guest_tournament_id === tournament!.id).length >= MAX_GUEST_UNITS) {
      return reply(400, { error: "too_many_units" });
    }
    guest = true;
  }

  if (scope === "full") {
    if (!POSITIONS.includes(position)) return reply(400, { error: "invalid_position" });
    const { data: taken } = await svc
      .from("club_members").select("user_id")
      .eq("club_id", club!.id).eq("position", position).eq("scope", "full").eq("active", true)
      .limit(1);
    if (taken?.length) return reply(409, { error: "position_taken" });
    // A Trưởng CLB of several clubs may be working on another of them right now.
    if (position === "truong_clb") {
      const { data: head } = await svc
        .from("club_head_links").select("user_id").eq("club_id", club!.id).eq("status", "approved").limit(1);
      if (head?.length) return reply(409, { error: "position_taken" });
    }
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

  if (guest) {
    const { data: unit, error: unitError } = await svc.from("clubs").insert({
      name: unitName,
      guest: true,
      guest_tournament_id: tournament!.id,
      listed: false,
      contact_person: fullName,
      phone: phone || null,
      email: email || null,
    }).select("id, name").single();
    if (unitError || !unit) {
      await svc.auth.admin.deleteUser(created.user.id);
      return reply(409, { error: unitError?.message?.includes("clubs_guest_name") ? "unit_taken" : "create_failed" });
    }
    club = unit;
  }

  const { error: linkError } = await svc.from("club_members").insert({
    user_id: created.user.id,
    club_id: club!.id,
    full_name: fullName,
    phone: phone || null,
    contact_email: email || null,
    scope,
    position: scope === "full" ? position : null,
    tournament_id: scope === "tournament" ? tournament?.id ?? null : null,
  });
  if (linkError) {
    await svc.auth.admin.deleteUser(created.user.id);
    if (guest) await svc.from("clubs").delete().eq("id", club!.id);
    const taken = linkError.message?.includes("one_per_position") || linkError.message?.includes("one_head");
    return reply(400, { error: taken ? "position_taken" : "create_failed" });
  }
  return reply(200, { club_name: club!.name, scope, login: username || email, tournament_name: tournament?.name ?? null });
});
