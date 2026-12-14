-- Bakery Loyalty CRM schema. Run in Supabase SQL Editor.
create extension if not exists pgcrypto;
create type public.app_role as enum ('owner','staff','customer');
create table public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 role public.app_role not null default 'customer',
 full_name text not null,
 phone text unique,
 created_at timestamptz not null default now()
);
create table public.customers (
 customer_id uuid primary key references public.profiles(id) on delete cascade,
 full_name text not null,
 phone text not null unique,
 created_at timestamptz not null default now()
);
create table public.loyalty_cards (
 id uuid primary key default gen_random_uuid(),
 customer_id uuid not null unique references public.customers(customer_id),
 stamp_balance integer not null default 0 check(stamp_balance between 0 and 9),
 cycle_number integer not null default 1,
 total_stamps_earned bigint not null default 0,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table public.rewards (
 id uuid primary key default gen_random_uuid(),
 name text not null default '₹100 off',
 stamps_required integer not null default 10 check(stamps_required=10),
 discount_amount numeric(10,2) not null default 100 check(discount_amount=100),
 minimum_bill numeric(10,2) not null default 500 check(minimum_bill=500),
 expiry_days integer not null default 7 check(expiry_days=7),
 active boolean not null default true
);
insert into public.rewards(name) values('₹100 off on minimum bill ₹500') on conflict do nothing;
create table public.purchases (
 id uuid primary key default gen_random_uuid(),
 customer_id uuid not null references public.customers(customer_id),
 staff_id uuid not null references public.profiles(id),
 bill_amount numeric(10,2) not null check(bill_amount>0),
 stamps_awarded integer not null default 0,
 transaction_status text not null default 'completed' check(transaction_status in ('completed','reversed')),
 created_at timestamptz not null default now()
);
create table public.stamp_ledger (
 id uuid primary key default gen_random_uuid(),
 customer_id uuid not null references public.customers(customer_id),
 purchase_id uuid references public.purchases(id),
 stamp_change integer not null,
 balance_after integer not null,
 entry_type text not null check(entry_type in ('earned','redeemed','reversal','adjustment')),
 created_at timestamptz not null default now()
);
create table public.customer_rewards (
 id uuid primary key default gen_random_uuid(),
 customer_id uuid not null references public.customers(customer_id),
 reward_id uuid not null references public.rewards(id),
 coupon_code text not null unique,
 status text not null default 'available' check(status in ('available','redeemed','expired','cancelled')),
 issued_at timestamptz not null default now(),
 expires_at timestamptz not null default (now()+interval '7 days'),
 redeemed_at timestamptz
);
create table public.redemptions (
 id uuid primary key default gen_random_uuid(),
 customer_reward_id uuid not null unique references public.customer_rewards(id),
 purchase_id uuid references public.purchases(id),
 staff_id uuid not null references public.profiles(id),
 discount_amount numeric(10,2) not null default 100,
 created_at timestamptz not null default now()
);
create table public.feedback (
 id uuid primary key default gen_random_uuid(),
 customer_id uuid not null references public.customers(customer_id),
 food_rating integer check(food_rating between 1 and 5),
 service_rating integer check(service_rating between 1 and 5),
 comment text,
 created_at timestamptz not null default now()
);
create index purchases_customer_date_idx on public.purchases(customer_id,created_at desc);
create index rewards_customer_status_idx on public.customer_rewards(customer_id,status);

create or replace function public.current_role() returns public.app_role
language sql stable security definer set search_path=public as $$
 select role from public.profiles where id=auth.uid();
$$;
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path=public as $$
declare nm text; ph text;
begin
 nm:=coalesce(new.raw_user_meta_data->>'full_name','Customer');
 ph:=coalesce(new.phone,new.raw_user_meta_data->>'phone');
 insert into public.profiles(id,role,full_name,phone) values(new.id,'customer',nm,ph)
 on conflict(id) do update set full_name=excluded.full_name,phone=excluded.phone;
 if ph is not null then
  insert into public.customers(customer_id,full_name,phone) values(new.id,nm,ph) on conflict(customer_id) do update set full_name=excluded.full_name,phone=excluded.phone;
  insert into public.loyalty_cards(customer_id) values(new.id) on conflict(customer_id) do nothing;
 end if;
 return new;
end; $$;
create trigger on_auth_user_created after insert or update of phone on auth.users for each row execute procedure public.handle_new_user();

create or replace function public.staff_find_customer(p_phone text)
returns table(customer_id uuid,full_name text,phone text,stamp_balance integer)
language plpgsql security definer set search_path=public as $$
begin
 if public.current_role() not in ('owner','staff') then raise exception 'Not authorized'; end if;
 return query select c.customer_id,c.full_name,c.phone,l.stamp_balance from public.customers c join public.loyalty_cards l using(customer_id) where c.phone=p_phone limit 1;
end; $$;
create or replace function public.staff_record_purchase(p_customer_id uuid,p_bill_amount numeric)
returns jsonb language plpgsql security definer set search_path=public as $$
declare stamps integer; bal integer; pid uuid; coupon text; rewardid uuid;
begin
 if public.current_role() not in ('owner','staff') then raise exception 'Not authorized'; end if;
 if p_bill_amount<=0 then raise exception 'Bill amount must be positive'; end if;
 if not exists(select 1 from public.customers where customer_id=p_customer_id) then raise exception 'Customer not found'; end if;
 stamps:=floor(p_bill_amount/500)::integer;
 insert into public.purchases(customer_id,staff_id,bill_amount,stamps_awarded) values(p_customer_id,auth.uid(),p_bill_amount,stamps) returning id into pid;
 select stamp_balance into bal from public.loyalty_cards where customer_id=p_customer_id for update;
 bal:=bal+stamps;
 while bal>=10 loop
  bal:=bal-10;
  select id into rewardid from public.rewards where active=true limit 1;
  coupon:=upper(substr(encode(gen_random_bytes(8),'hex'),1,12));
  insert into public.customer_rewards(customer_id,reward_id,coupon_code,expires_at) values(p_customer_id,rewardid,coupon,now()+interval '7 days');
 end loop;
 update public.loyalty_cards set stamp_balance=bal,total_stamps_earned=total_stamps_earned+stamps,updated_at=now() where customer_id=p_customer_id;
 insert into public.stamp_ledger(customer_id,purchase_id,stamp_change,balance_after,entry_type) values(p_customer_id,pid,stamps,bal,'earned');
 return jsonb_build_object('purchase_id',pid,'stamps_awarded',stamps,'new_balance',bal);
end; $$;
create or replace function public.staff_redeem_coupon(p_coupon_code text,p_bill_amount numeric)
returns jsonb language plpgsql security definer set search_path=public as $$
declare rw public.customer_rewards%rowtype; rid uuid;
begin
 if public.current_role() not in ('owner','staff') then raise exception 'Not authorized'; end if;
 if p_bill_amount<500 then raise exception 'Minimum bill for redemption is ₹500'; end if;
 select * into rw from public.customer_rewards where coupon_code=upper(trim(p_coupon_code)) for update;
 if not found then raise exception 'Coupon not found'; end if;
 if rw.status<>'available' then raise exception 'Coupon is not available'; end if;
 if rw.expires_at<now() then update public.customer_rewards set status='expired' where id=rw.id; raise exception 'Coupon expired'; end if;
 update public.customer_rewards set status='redeemed',redeemed_at=now() where id=rw.id;
 insert into public.redemptions(customer_reward_id,staff_id,discount_amount) values(rw.id,auth.uid(),100) returning id into rid;
 return jsonb_build_object('redemption_id',rid,'discount_amount',100,'customer_id',rw.customer_id);
end; $$;

alter table public.profiles enable row level security;
alter table public.customers enable row level security;
alter table public.loyalty_cards enable row level security;
alter table public.purchases enable row level security;
alter table public.stamp_ledger enable row level security;
alter table public.rewards enable row level security;
alter table public.customer_rewards enable row level security;
alter table public.redemptions enable row level security;
alter table public.feedback enable row level security;
create policy profile_read_self_or_owner on public.profiles for select using(id=auth.uid() or public.current_role()='owner');
create policy customer_read_self_or_staff on public.customers for select using(customer_id=auth.uid() or public.current_role() in ('owner','staff'));
create policy card_read_self_or_staff on public.loyalty_cards for select using(customer_id=auth.uid() or public.current_role() in ('owner','staff'));
create policy purchase_read_self_or_staff on public.purchases for select using(customer_id=auth.uid() or public.current_role() in ('owner','staff'));
create policy ledger_read_self_or_staff on public.stamp_ledger for select using(customer_id=auth.uid() or public.current_role() in ('owner','staff'));
create policy rewards_read_authenticated on public.rewards for select to authenticated using(true);
create policy customer_rewards_read_self_or_staff on public.customer_rewards for select using(customer_id=auth.uid() or public.current_role() in ('owner','staff'));
create policy redemptions_read_staff_owner on public.redemptions for select using(public.current_role() in ('owner','staff'));
create policy feedback_insert_self on public.feedback for insert to authenticated with check(customer_id=auth.uid());
create policy feedback_read_self_or_owner on public.feedback for select using(customer_id=auth.uid() or public.current_role()='owner');
grant execute on function public.staff_find_customer(text) to authenticated;
grant execute on function public.staff_record_purchase(uuid,numeric) to authenticated;
grant execute on function public.staff_redeem_coupon(text,numeric) to authenticated;
grant execute on function public.current_role() to authenticated;
