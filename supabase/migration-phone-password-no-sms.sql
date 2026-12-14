-- Run ONCE in Supabase SQL Editor if the earlier Bakery Loyalty CRM schema
-- has already been installed. Do NOT run schema.sql again on an existing DB.
-- This migration supports self-registration with mobile number + password.
-- Supabase Email/Password Auth is used internally with a synthetic email alias.

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  nm text;
  ph text;
begin
  nm := nullif(trim(new.raw_user_meta_data->>'full_name'), '');
  if nm is null then nm := 'Customer'; end if;

  -- The PWA stores the normalized +91/E.164 number in user metadata.
  ph := nullif(trim(new.raw_user_meta_data->>'phone'), '');

  if ph is null then
    raise exception 'A mobile number is required to create a loyalty account';
  end if;

  insert into public.profiles (id, role, full_name, phone)
  values (new.id, 'customer', nm, ph)
  on conflict (id) do update
    set full_name = excluded.full_name,
        phone = excluded.phone;

  -- phone has a UNIQUE constraint, so a second account cannot claim
  -- a mobile number already registered to another customer.
  insert into public.customers (customer_id, full_name, phone)
  values (new.id, nm, ph)
  on conflict (customer_id) do update
    set full_name = excluded.full_name,
        phone = excluded.phone;

  insert into public.loyalty_cards (customer_id)
  values (new.id)
  on conflict (customer_id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute procedure public.handle_new_user();

-- Restrict privileged CRM RPCs to signed-in users. The functions also
-- enforce owner/staff roles internally before performing any action.
revoke all on function public.current_role() from public, anon;
grant execute on function public.current_role() to authenticated;

revoke all on function public.staff_find_customer(text) from public, anon;
grant execute on function public.staff_find_customer(text) to authenticated;

revoke all on function public.staff_record_purchase(uuid, numeric) from public, anon;
grant execute on function public.staff_record_purchase(uuid, numeric) to authenticated;

revoke all on function public.staff_redeem_coupon(text, numeric) from public, anon;
grant execute on function public.staff_redeem_coupon(text, numeric) to authenticated;

-- Ensure RLS remains enabled on customer/business tables.
alter table public.profiles enable row level security;
alter table public.customers enable row level security;
alter table public.loyalty_cards enable row level security;
alter table public.purchases enable row level security;
alter table public.stamp_ledger enable row level security;
alter table public.rewards enable row level security;
alter table public.customer_rewards enable row level security;
alter table public.redemptions enable row level security;
alter table public.feedback enable row level security;
