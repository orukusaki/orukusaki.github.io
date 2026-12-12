-- Write-only log of user events on the website, e.g. a firmware flash from /update.
--
-- The site's anon key may insert rows but cannot read, update or delete them.
-- occurred_at and ip are set by the database, never by the client.

create table public.site_events (
    id                bigint      generated always as identity primary key,
    event_type        text        not null,
    occurred_at       timestamptz not null default now(),
    ip                inet,
    firmware_filename text,
    -- 64-bit device identifier as 16 lowercase hex characters. Not collected yet.
    device_id         text,

    constraint site_events_event_type_check
        check (event_type in ('firmware_flash')),
    constraint site_events_firmware_filename_check
        check (char_length(firmware_filename) between 1 and 255),
    constraint site_events_device_id_check
        check (device_id ~ '^[0-9a-f]{16}$'),
    constraint site_events_firmware_flash_needs_filename
        check (event_type <> 'firmware_flash' or firmware_filename is not null)
);

comment on table public.site_events is
    'Write-only event log from the website. Insert-only for anon; read with the service role or dashboard.';
comment on column public.site_events.ip is
    'Client IP from the first X-Forwarded-For entry of the API request; null if unavailable.';
comment on column public.site_events.device_id is
    '64-bit device ID as 16 lowercase hex characters (input is lowercased). Reserved; not collected yet.';

create index site_events_occurred_at_idx on public.site_events (occurred_at);

-- Fill in server-side fields. Runs before check constraints, so device_id is
-- lowercased before it is validated.
create function public.site_events_set_server_fields()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
    new.occurred_at := now();
    new.device_id := lower(new.device_id);

    -- request.headers is set by PostgREST for API requests. Anything unparseable
    -- leaves ip null rather than rejecting the event.
    begin
        new.ip := nullif(
            trim(split_part(
                nullif(current_setting('request.headers', true), '')::json ->> 'x-forwarded-for',
                ',', 1)),
            '')::inet;
    exception when others then
        new.ip := null;
    end;

    return new;
end;
$$;

revoke all on function public.site_events_set_server_fields() from public, anon, authenticated;

create trigger site_events_set_server_fields
    before insert on public.site_events
    for each row execute function public.site_events_set_server_fields();

-- Supabase grants all privileges on new public tables to anon and authenticated by
-- default. Remove them, then allow anon to insert only the client-supplied columns.
-- Clients must insert without RETURNING (supabase-js: no .select()), as anon cannot read.
revoke all on table public.site_events from anon, authenticated;
grant insert (event_type, firmware_filename, device_id) on table public.site_events to anon;

alter table public.site_events enable row level security;

create policy "Anyone can record a site event"
    on public.site_events
    for insert
    to anon
    with check (true);
