// Public sign-up for club accounts:
// - A Trưởng CLB signs up with the name and phone the federation typed in its list of Trưởng CLB
//   (head_invites, request of 2026-12-14: `head: true`, no code). A personal code sent before
//   (request of 2026-12-12) still works, with no end date now. Either way the account is a Trưởng
//   CLB with no club yet: it fills its profile, waits for the federation's verification, then adds
//   its clubs. The record becomes the account's "Bản liên đoàn lưu". HLV and trợ giảng accounts
//   are created by the Trưởng CLB (Edge Function club-staff).
// - Club codes no longer make accounts (club_code_retired).
// - The tournament-only code allows accounts that only use the "Giải đấu" page.
// - Without a code, a unit signs up for one tournament that is open for registration: it gets
//   a guest unit of its own (not listed in the club directory). Tournament-only accounts are
//   bound to their tournament and removed 7 days after it ends.
// The account signs in with a username (stored as <username>@USERNAME_DOMAIN, never emailed);
// the email, when given, is only kept for contact. No confirmation email is needed: the record
// or code (or, for a guest unit, the open tournament) is the proof of membership.
import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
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
  const tournamentId = String(body.tournament_id ?? "").trim();
  const unitName = String(body.unit_name ?? "").trim().replace(/\s+/g, " ");
  // A Trưởng CLB found in the federation's list by name and phone.
  const byName = body.head === true;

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
  if (!byName && code && code.length < 6) return reply(400, { error: "invalid_code" });
  if (!byName && tournamentId && !UUID.test(tournamentId)) return reply(400, { error: "invalid_tournament" });
  if (!byName && !code && !tournamentId) return reply(400, { error: "invalid_code" });

  const svc = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const now = new Date().toISOString();
  // The tournament a tournament-only account is bound to: open for registration right now.
  let tournament: { id: string; name: string } | null = null;
  if (tournamentId && !byName) {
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
  // A Trưởng CLB record (by name and phone, or by a code sent before): the account has no club
  // until the federation verifies one.
  let invite: { id: string; full_name: string } | null = null;
  if (byName) {
    const { data: id, error: findError } = await svc.rpc("find_head_invite", { p_name: fullName, p_phone: phone });
    if (findError) return reply(400, { error: "create_failed" });
    if (!id) {
      // the same messages as step 1 of the form (head_signup_match)
      const { error: matchError } = await svc.rpc("head_signup_match", { p_name: fullName, p_phone: phone });
      return reply(400, { error: matchError?.message === "head_already_registered" ? "head_already_registered" : "head_not_found" });
    }
    const { data: record } = await svc.from("head_invites").select("id, full_name").eq("id", id).maybeSingle();
    if (!record) return reply(400, { error: "head_not_found" });
    invite = record;
    scope = "full";
  } else if (code) {
    const { data: headInvite } = await svc
      .from("head_invites").select("id, full_name").eq("code", code.toUpperCase()).is("used_by", null).maybeSingle();
    if (headInvite) {
      invite = headInvite;
      scope = "full";
    } else {
      const { data: tournamentClub } = await svc
        .from("clubs").select("id, name").eq("tournament_code", code).gt("tournament_code_expires_at", now).maybeSingle();
      if (!tournamentClub) {
        const { data: oldClubCode } = await svc.from("clubs").select("id").eq("access_code", code).limit(1);
        return reply(400, { error: oldClubCode?.length ? "club_code_retired" : "invalid_code" });
      }
      club = tournamentClub;
    }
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

  const { data: existing } = await svc.rpc("auth_user_id_by_email", { p_email: login });
  if (existing) return reply(409, { error: username ? "username_taken" : "email_exists" });

  // Found by name and phone: the name as the federation wrote it (the match ignores accents).
  const accountName = byName && invite ? invite.full_name : fullName;
  const { data: created, error } = await svc.auth.admin.createUser({
    email: login,
    password,
    email_confirm: true,
    user_metadata: { full_name: accountName, role: "coach" },
  });
  if (error || !created.user) {
    return reply(400, { error: error?.code === "weak_password" ? "weak_password" : "create_failed" });
  }

  if (invite) {
    // One account per record, even when two people send it at the same moment.
    const { data: claimed } = await svc
      .from("head_invites").update({ used_by: created.user.id, used_at: new Date().toISOString() })
      .eq("id", invite.id).is("used_by", null).select("id");
    if (!claimed?.length) {
      await svc.auth.admin.deleteUser(created.user.id);
      return reply(400, { error: byName ? "head_already_registered" : "invalid_code" });
    }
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
    club_id: club?.id ?? null,
    full_name: accountName,
    phone: phone || null,
    contact_email: email || null,
    scope,
    position: invite ? "truong_clb" : null,
    tournament_id: scope === "tournament" ? tournament?.id ?? null : null,
  });
  if (linkError) {
    // deleting the account frees the record again (head_invites.used_by is set null)
    await svc.auth.admin.deleteUser(created.user.id);
    if (invite) await svc.from("head_invites").update({ used_at: null }).eq("id", invite.id).is("used_by", null);
    if (guest) await svc.from("clubs").delete().eq("id", club!.id);
    return reply(400, { error: "create_failed" });
  }
  return reply(200, { club_name: club?.name ?? null, scope, login: username || email, tournament_name: tournament?.name ?? null });
});
