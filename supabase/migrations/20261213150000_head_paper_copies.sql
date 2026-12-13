-- "Bản liên đoàn lưu" (request of 2026-12-13): the federation keeps its own copy of each Trưởng
-- CLB's papers to compare with the ones the person sends with the profile (account_profiles):
-- CCCD front and back, the application and the founding decision, plus a note.
--
-- club_head_id_cards (migration 20261210120000) already holds the CCCD per Trưởng CLB account,
-- with its RLS (read: view_head_records = masters, chủ tịch, tổng thư ký, kế toán; write:
-- head_records = masters, tổng thư ký, kế toán), its stamp trigger and the storage policies on
-- documents/head-records/. It was empty on 2026-12-13. This adds the other two papers and the
-- note; the app writes the row itself. Table-level grants cover the new columns.

alter table public.club_head_id_cards
  add column application_path text
    constraint club_head_id_cards_application_path_check check (application_path is null or application_path like 'head-records/%'),
  add column decision_path text
    constraint club_head_id_cards_decision_path_check check (decision_path is null or decision_path like 'head-records/%'),
  add column note text
    constraint club_head_id_cards_note_check check (note is null or length(note) <= 500);
