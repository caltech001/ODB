-- Open Door Bakery: database setup.
-- Run once in the Supabase SQL Editor of a new project, then run seed.sql.
-- Based on docs/Bakery_Reservation_MVP_Database_Schema.docx. The README lists what differs.
-- Everything runs in one transaction, so an error leaves nothing half-created.

begin;

-- 1. Tables ------------------------------------------------------------------

-- Staff who can use /admin. Logins themselves live in Supabase Auth.
create table public.users (
  id uuid primary key references auth.users on delete cascade,
  email text not null unique,
  full_name text not null,
  role text not null default 'admin' check (role in ('admin', 'staff')),
  created_at timestamptz not null default now()
);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  price numeric(10, 2) not null check (price >= 0),
  category text not null check (category in ('Loaves', 'Rolls', 'Specialty')),
  stock_status text not null default 'in_stock'
    check (stock_status in ('in_stock', 'low_stock', 'sold_out')),
  stock_count integer check (stock_count >= 0), -- empty = not tracked
  image_url text,
  created_at timestamptz not null default now()
);

-- Short, human-friendly order references: BK-1001, BK-1002, ...
create sequence public.order_ref_seq start 1001;

create table public.orders (
  id uuid primary key default gen_random_uuid(),
  order_ref text not null unique default ('BK-' || nextval('public.order_ref_seq')),
  customer_name text not null,
  customer_phone text not null,
  payment_method text not null check (payment_method in ('cash_on_pickup', 'momo')),
  -- Staff set this by hand in the MVP. A payment gateway could set it later.
  payment_status text not null default 'unpaid' check (payment_status in ('unpaid', 'paid')),
  momo_reference text,
  pickup_time timestamptz not null,
  total numeric(10, 2) not null default 0,
  status text not null default 'pending'
    check (status in ('pending', 'ready', 'completed', 'cancelled')),
  created_at timestamptz not null default now()
);

create index orders_phone_status_idx on public.orders (customer_phone, status);
create index orders_status_pickup_idx on public.orders (status, pickup_time);

create table public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders (id) on delete cascade,
  product_id uuid not null references public.products (id) on delete restrict,
  quantity integer not null check (quantity > 0),
  unit_price numeric(10, 2) not null -- price at the time of ordering
);

create index order_items_order_idx on public.order_items (order_id);

-- 2. Stock rules -------------------------------------------------------------

-- The badge follows the count: 0 is Sold Out, 1 to 3 is Almost Done, more is In Stock.
-- Tapping Sold Out sets a tracked count to 0. To restock, enter the new count.
-- Staff may still tap Almost Done early while the count is above 3.
create function public.sync_stock()
returns trigger
language plpgsql
as $$
begin
  if new.stock_count is null then
    return new;
  end if;

  if new.stock_status = 'sold_out'
     and (tg_op = 'INSERT' or old.stock_status <> 'sold_out') then
    new.stock_count := 0;
  elsif tg_op = 'UPDATE' and new.stock_count is distinct from old.stock_count then
    new.stock_status := 'in_stock';
  end if;

  if new.stock_count = 0 then
    new.stock_status := 'sold_out';
  elsif new.stock_count <= 3 then
    new.stock_status := 'low_stock';
  end if;

  return new;
end;
$$;

create trigger products_sync_stock before insert or update on public.products
  for each row execute function public.sync_stock();

-- 3. Placing an order --------------------------------------------------------

-- Customers are not logged in and cannot touch the orders table, so this function
-- does it for them: checks the input, locks and reduces stock, saves the order,
-- and returns the order reference and total.
create function public.place_order(
  p_customer_name text,
  p_customer_phone text,
  p_payment_method text,
  p_momo_reference text,
  p_pickup_time timestamptz,
  p_items jsonb -- array of {product_id, quantity}
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_item record;
  v_product public.products;
  v_order_id uuid;
  v_order_ref text;
  v_momo_reference text := nullif(trim(p_momo_reference), '');
  v_total numeric(10, 2) := 0;
begin
  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception 'EMPTY_ORDER';
  end if;

  if length(trim(coalesce(p_customer_name, ''))) not between 2 and 100
     or coalesce(p_customer_phone, '') !~ '^0[0-9]{9}$'
     or length(v_momo_reference) > 100 then
    raise exception 'INVALID_DETAILS';
  end if;

  if p_payment_method is null or p_payment_method not in ('cash_on_pickup', 'momo') then
    raise exception 'INVALID_PAYMENT_METHOD';
  end if;

  -- Within the next 24 hours, with 5 minutes' grace for a slow checkout
  if p_pickup_time is null
     or p_pickup_time < now() - interval '5 minutes'
     or p_pickup_time > now() + interval '1 day' then
    raise exception 'INVALID_PICKUP_TIME';
  end if;

  -- One order at a time per phone, so simultaneous taps cannot pass the limit
  perform pg_advisory_xact_lock(hashtextextended(p_customer_phone, 0));

  if (select count(*) from public.orders
      where customer_phone = p_customer_phone and status = 'pending') >= 3 then
    raise exception 'TOO_MANY_ORDERS';
  end if;

  insert into public.orders
    (customer_name, customer_phone, payment_method, momo_reference, pickup_time)
  values (
    trim(p_customer_name), p_customer_phone, p_payment_method,
    case when p_payment_method = 'momo' then v_momo_reference end,
    p_pickup_time
  )
  returning id, order_ref into v_order_id, v_order_ref;

  for v_item in
    select (i->>'product_id')::uuid as product_id, sum((i->>'quantity')::integer) as quantity
    from jsonb_array_elements(p_items) as i
    group by 1 order by 1
  loop
    if v_item.quantity is null or v_item.quantity not between 1 and 20 then
      raise exception 'INVALID_QUANTITY';
    end if;

    select * into v_product from public.products
    where id = v_item.product_id for update;

    if not found or v_product.stock_status = 'sold_out' then
      raise exception 'SOLD_OUT:%', v_item.product_id;
    end if;

    if v_product.stock_count < v_item.quantity then
      raise exception 'NOT_ENOUGH:%:%', v_item.product_id, v_product.stock_count;
    end if;

    insert into public.order_items (order_id, product_id, quantity, unit_price)
    values (v_order_id, v_item.product_id, v_item.quantity, v_product.price);

    update public.products set stock_count = stock_count - v_item.quantity
    where id = v_item.product_id and stock_count is not null;

    v_total := v_total + v_product.price * v_item.quantity;
  end loop;

  update public.orders set total = v_total where id = v_order_id;

  return jsonb_build_object('order_ref', v_order_ref, 'total', v_total);
end;
$$;

-- 4. Cancelling an order returns its bread to stock --------------------------

create function public.handle_cancel()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if old.status = 'cancelled' and new.status <> 'cancelled' then
    raise exception 'ORDER_ALREADY_CANCELLED';
  end if;

  if new.status = 'cancelled' and old.status <> 'cancelled' then
    -- Lock in the same order as place_order, so the two cannot deadlock
    perform 1 from public.products
    where id in (select product_id from public.order_items where order_id = new.id)
    order by id for update;

    update public.products p set stock_count = p.stock_count + i.quantity
    from public.order_items i
    where i.order_id = new.id and i.product_id = p.id and p.stock_count is not null;
  end if;

  return new;
end;
$$;

create trigger orders_handle_cancel before update of status on public.orders
  for each row execute function public.handle_cancel();

-- 5. Permissions -------------------------------------------------------------

-- Is the current user a staff member?
create function public.is_staff()
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (select 1 from public.users where id = auth.uid());
$$;

alter table public.users enable row level security;
alter table public.products enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;

create policy "Staff read own profile" on public.users
  for select to authenticated using (id = auth.uid());

create policy "Anyone can read products" on public.products
  for select using (true);

create policy "Staff manage products" on public.products
  for all to authenticated using (public.is_staff()) with check (public.is_staff());

create policy "Staff read orders" on public.orders
  for select to authenticated using (public.is_staff());

create policy "Staff update orders" on public.orders
  for update to authenticated using (public.is_staff()) with check (public.is_staff());

create policy "Staff read order items" on public.order_items
  for select to authenticated using (public.is_staff());

-- Some Supabase projects give the public roles full access to new tables. Remove
-- that first, so that only the grants below apply. RLS still decides which rows.
revoke all on public.users, public.products, public.orders, public.order_items
  from anon, authenticated;
revoke all on sequence public.order_ref_seq from anon, authenticated;

grant select on public.products to anon, authenticated;
grant insert, update, delete on public.products to authenticated;
grant select on public.users, public.orders, public.order_items to authenticated;
grant update (status, payment_status) on public.orders to authenticated;

revoke execute on function
  public.place_order(text, text, text, text, timestamptz, jsonb),
  public.is_staff(), public.sync_stock(), public.handle_cancel()
  from public, anon, authenticated;
grant execute on function public.place_order(text, text, text, text, timestamptz, jsonb)
  to anon, authenticated;
grant execute on function public.is_staff() to authenticated;

-- 6. Realtime: push stock and order changes to open screens ------------------

alter publication supabase_realtime add table public.products, public.orders;

commit;
