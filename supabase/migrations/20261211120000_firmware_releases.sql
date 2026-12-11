-- Firmware releases offered by the web updater (/update).
-- The .bin files live in the public "firmware" storage bucket; storage_path is the
-- object path inside that bucket.

create table public.firmware_releases (
    id           bigint generated always as identity primary key,
    version      text        not null unique,
    channel      text        not null check (channel in ('stable', 'beta')),
    storage_path text        not null,
    published    boolean     not null default true,
    released_at  timestamptz not null default now()
);

comment on table public.firmware_releases is
    'Firmware builds listed by the web updater. Unpublished rows are hidden from the site.';

alter table public.firmware_releases enable row level security;

-- The site reads with the anon key: it may see published rows and nothing else.
-- Writes are done from the Supabase dashboard or with the service role, which bypasses RLS.
create policy "Published firmware releases are readable by anyone"
    on public.firmware_releases
    for select
    to anon, authenticated
    using (published);

grant select on public.firmware_releases to anon, authenticated;

-- Public bucket: objects are downloadable by URL without a storage policy.
-- No list/insert policies are created, so anon users cannot list or upload.
insert into storage.buckets (id, name, public)
values ('firmware', 'firmware', true)
on conflict (id) do nothing;

-- Backfill the releases that were previously hard-coded in src/js/updater.js.
-- Upload the matching files from static/firmware/ to the bucket at these paths.
insert into public.firmware_releases (version, channel, storage_path, released_at) values
    ('1.0.1-stable', 'stable', '1.0.1-stable.bin', '2026-06-29T15:54:47+01:00'),
    ('1.0.2-stable', 'stable', '1.0.2-stable.bin', '2026-07-11T12:59:50+01:00'),
    ('1.0.3-stable', 'stable', '1.0.3-stable.bin', '2026-08-15T13:42:02+01:00');
