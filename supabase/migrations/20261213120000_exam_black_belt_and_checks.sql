-- Belt exams: black belt and the federation's check levels (the user's answers of 2026-12-13, after
-- sending the federation's recognition decision form).
--   * "Huyền đai Nhất đẳng" can be an exam target; the decision prints it "Đai đen".
--   * "Kiểm tra đai đỏ" and "Kiểm tra đai nâu lần 2" are check levels: a pass reads "Đạt" on the
--     decision but gives neither a belt certificate nor a new belt in the profile.

alter table public.belt_exam_entries drop constraint belt_exam_entries_target_belt_list;
alter table public.belt_exam_entries add constraint belt_exam_entries_target_belt_list check (target_belt in (
  'Đai vàng', 'Đai cam', 'Đai xanh lá', 'Đai xanh dương', 'Kiểm tra đai đỏ', 'Đai đỏ', 'Đai nâu cấp 1',
  'Kiểm tra đai nâu lần 2', 'Huyền đai Nhất đẳng')) not valid;

-- Body of 20261210170000_belt_exam_honors.sql (identical to the live one on 2026-12-13), with check
-- levels left out of the belt update and the certificates, and their certificates revoked if an
-- earlier run made any.
create or replace function public.publish_exam_results(p_exam uuid)
returns int language plpgsql security definer set search_path = public as $$
declare
  e public.belt_exams;
  f public.federation_info;
  r record;
  n int := 0;
begin
  if not public.has_cap('exams') then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  select * into e from public.belt_exams where id = p_exam;
  if not found then
    raise exception 'exam_not_found' using errcode = 'P0001';
  end if;
  select * into f from public.federation_info where id = 1;

  for r in
    select en.*, a.portrait_path, c.name as club_name
    from public.belt_exam_entries en
    left join public.athletes a on a.id = en.athlete_id
    left join public.clubs c on c.id = en.club_id
    where en.exam_id = p_exam and en.result in ('passed', 'top', 'runner_up')
      and en.target_belt not like 'Kiểm tra %'
  loop
    if r.athlete_id is not null then
      update public.athletes set belt_rank = r.target_belt
       where id = r.athlete_id and belt_rank is distinct from r.target_belt;
    end if;
    insert into public.certificates (kind, source_id, athlete_id, club_id, full_name, gender, birth_year, club_name,
                                     portrait_path, event_name, event_date, detail, signer_name, signer_title)
    values ('belt', r.id, r.athlete_id, r.club_id, r.full_name, r.gender, r.birth_year, r.club_name,
            r.portrait_path, e.name, e.exam_date,
            'Đạt ' || r.target_belt
              || case r.result when 'top' then ' – Thủ khoa' when 'runner_up' then ' – Á khoa' else '' end,
            f.signer_name, f.signer_title)
    on conflict (kind, source_id) do update
      set athlete_id = excluded.athlete_id, club_id = excluded.club_id, full_name = excluded.full_name,
          gender = excluded.gender, birth_year = excluded.birth_year, club_name = excluded.club_name,
          portrait_path = excluded.portrait_path, event_name = excluded.event_name, event_date = excluded.event_date,
          detail = excluded.detail, signer_name = excluded.signer_name, signer_title = excluded.signer_title,
          revoked = false;
    n := n + 1;
  end loop;

  update public.certificates c set revoked = true
   where c.kind = 'belt'
     and c.source_id in (select id from public.belt_exam_entries
                          where exam_id = p_exam
                            and (result not in ('passed', 'top', 'runner_up') or target_belt like 'Kiểm tra %'));
  update public.belt_exams set status = 'completed' where id = p_exam;
  return n;
end $$;
