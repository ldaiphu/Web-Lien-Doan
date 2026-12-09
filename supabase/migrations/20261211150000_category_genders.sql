-- Gender of each tournament category ("Nội dung thi đấu"): {"<category>": "Nam" | "Nữ"}; a category
-- missing from the map is open to both. The app offers only matching profiles when clubs register
-- athletes and refuses a mismatch (client side, like the category age groups).
alter table public.tournaments
  add column if not exists category_genders jsonb not null default '{}'::jsonb
    check (jsonb_typeof(category_genders) = 'object');
