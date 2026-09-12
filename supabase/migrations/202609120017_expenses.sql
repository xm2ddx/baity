-- Phase 5c: what the household actually spent.
--
-- Money rules (§32, DATABASE.md): exact numeric(19,4) with an explicit currency,
-- never a float. The amount crosses the wire as a decimal string because a JSON
-- number is a double on the way in, and 0.1 + 0.2 is not 0.3 in a ledger.
--
-- Two more rules the schema enforces rather than the UI:
--   * an amount is never negative — a refund is its own row with its own kind,
--     so the history says what happened instead of hiding it in a sign;
--   * totals are per currency, because adding SAR to USD without a sourced and
--     dated rate produces a number that means nothing.
begin;

-- Phase 5a did not need it, but a composite foreign key can only point at a
-- unique key: this is what keeps an expense from citing another home's history.
alter table public.maintenance_events add constraint maintenance_events_home_id_key
  unique (home_id, id);

create table public.expenses (
  id uuid primary key default gen_random_uuid(),
  home_id uuid not null references public.homes(id) on delete cascade,
  asset_id uuid,
  maintenance_event_id uuid,
  amount numeric(19,4) not null check (amount >= 0),
  currency_code char(3) not null references public.currency_codes(code),
  occurred_on date not null,
  expense_kind text not null check (expense_kind in
    ('purchase','installation','maintenance','repair','replacement','refund','other')),
  notes text check (notes is null or char_length(notes) <= 2000),
  revision bigint not null default 1 check (revision > 0),
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (home_id, id),
  foreign key (home_id, asset_id) references public.assets(home_id, id) on delete restrict,
  foreign key (home_id, maintenance_event_id)
    references public.maintenance_events(home_id, id) on delete restrict
);
create index expenses_home_idx on public.expenses(home_id, currency_code, occurred_on desc, id);
create index expenses_asset_idx on public.expenses(home_id, asset_id) where asset_id is not null;

alter table public.expenses enable row level security;
revoke all on public.expenses from public, anon, authenticated;
grant select on public.expenses to authenticated;
-- A viewer sees no amounts: what a household spends is not part of a read-only
-- guest's scope, and the authorization matrix keeps it that way.
create policy expenses_read on public.expenses for select to authenticated
  using (private.home_role(home_id) in ('OWNER','ADMIN','MEMBER'));

/*
 * Parses and validates a decimal string against the currency's own precision.
 * SAR allows two decimals; a third is a typo or a unit mix-up, not a rounding
 * opportunity, so it is refused rather than silently truncated.
 */
create function private.parse_money(p_amount text, p_currency char(3)) returns numeric
language plpgsql stable set search_path='' as $$
declare v_amount numeric; v_minor smallint;
begin
  if p_amount is null or p_amount !~ '^[0-9]{1,15}(\.[0-9]{1,4})?$' then
    raise exception using errcode='22023', message='invalid_amount';
  end if;
  select minor_units into v_minor from public.currency_codes where code = p_currency;
  if not found then raise exception using errcode='22023', message='unknown_currency'; end if;
  v_amount := p_amount::numeric;
  if scale(v_amount) > v_minor then
    raise exception using errcode='22023', message='amount_precision';
  end if;
  return v_amount;
end $$;
revoke all on function private.parse_money(text, char) from public, anon, authenticated;

create function public.save_expense(p_home uuid, p_asset uuid, p_event uuid, p_amount text,
  p_currency char(3), p_occurred_on date, p_kind text, p_notes text,
  p_expense uuid, p_revision bigint, p_key uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare actor uuid; result uuid; request bytea; receipt private.operation_receipts;
  v_amount numeric; current bigint;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN','MEMBER']);
  actor := private.current_actor();
  if p_key is null or p_occurred_on is null or p_kind is null
     or p_kind not in ('purchase','installation','maintenance','repair','replacement','refund','other')
  then raise exception using errcode='22023', message='invalid_input'; end if;
  -- Money cannot have been spent tomorrow.
  if p_occurred_on > current_date then
    raise exception using errcode='22023', message='occurred_in_future';
  end if;
  v_amount := private.parse_money(p_amount, p_currency);
  if p_asset is not null and not exists(
    select 1 from public.assets where id = p_asset and home_id = p_home)
  then raise exception using errcode='42501', message='not_found'; end if;
  if p_event is not null and not exists(
    select 1 from public.maintenance_events where id = p_event and home_id = p_home)
  then raise exception using errcode='42501', message='not_found'; end if;

  if p_expense is null then
    request := sha256(convert_to(jsonb_build_array(p_home, p_asset, p_event, v_amount::text,
      p_currency, p_occurred_on, p_kind, btrim(p_notes))::text, 'UTF8'));
    select * into receipt from private.operation_receipts
      where actor_id = actor and operation = 'save_expense' and key = p_key;
    if found then
      if receipt.request_hash <> request then
        raise exception using errcode='22023', message='idempotency_conflict';
      end if;
      return receipt.result_id;
    end if;
    if (select count(*) from public.expenses where home_id = p_home) >= 5000
    then raise exception using errcode='22023', message='expense_limit'; end if;
    insert into public.expenses(home_id, asset_id, maintenance_event_id, amount, currency_code,
      occurred_on, expense_kind, notes, created_by)
    values (p_home, p_asset, p_event, v_amount, p_currency, p_occurred_on, p_kind,
      nullif(btrim(p_notes), ''), actor)
    returning id into result;
    insert into private.operation_receipts values(actor,'save_expense',p_key,request,result,now());
    perform private.audit('expense_recorded', p_home, result);
    return result;
  end if;

  select revision into current from public.expenses
    where id = p_expense and home_id = p_home for update;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if p_revision is distinct from current then
    raise exception using errcode='40001', message='revision_conflict';
  end if;
  update public.expenses set asset_id = p_asset, maintenance_event_id = p_event,
    amount = v_amount, currency_code = p_currency, occurred_on = p_occurred_on,
    expense_kind = p_kind, notes = nullif(btrim(p_notes), ''),
    revision = revision + 1, updated_at = now()
  where id = p_expense;
  perform private.audit('expense_updated', p_home, p_expense);
  return p_expense;
end $$;

-- Deleting spending is deleting history, so it stays with the owner and admin.
create function public.delete_expense(p_home uuid, p_expense uuid, p_revision bigint)
returns void language plpgsql security definer set search_path='' as $$
declare current bigint;
begin
  perform private.lock_home(p_home, array['OWNER','ADMIN']);
  select revision into current from public.expenses
    where id = p_expense and home_id = p_home for update;
  if not found then raise exception using errcode='42501', message='not_found'; end if;
  if p_revision is distinct from current then
    raise exception using errcode='40001', message='revision_conflict';
  end if;
  delete from public.expenses where id = p_expense;
  perform private.audit('expense_deleted', p_home, p_expense);
end $$;

-- Amounts leave as strings for the same reason they arrive as strings.
create function public.list_expenses(p_home uuid, p_asset uuid default null,
  p_from date default null, p_to date default null)
returns table(id uuid, asset_id uuid, maintenance_event_id uuid, amount text,
  currency_code char(3), occurred_on date, expense_kind text, notes text, revision bigint)
language sql stable security definer set search_path='' as $$
  select e.id, e.asset_id, e.maintenance_event_id, e.amount::text, e.currency_code,
    e.occurred_on, e.expense_kind, e.notes, e.revision
  from public.expenses e
  where e.home_id = p_home
    and (p_asset is null or e.asset_id = p_asset)
    and (p_from is null or e.occurred_on >= p_from)
    and (p_to is null or e.occurred_on <= p_to)
    and private.home_role(p_home) in ('OWNER','ADMIN','MEMBER')
  order by e.occurred_on desc, e.id
  limit 500
$$;

/*
 * Totals, grouped by currency and never across it. A refund is reported on its
 * own line rather than netted off, so the screen can show what was spent and
 * what came back instead of one number that hides both.
 */
create function public.expense_totals(p_home uuid, p_from date default null, p_to date default null)
returns table(currency_code char(3), expense_kind text, total text, entries bigint)
language sql stable security definer set search_path='' as $$
  select e.currency_code, e.expense_kind, sum(e.amount)::text, count(*)
  from public.expenses e
  where e.home_id = p_home
    and (p_from is null or e.occurred_on >= p_from)
    and (p_to is null or e.occurred_on <= p_to)
    and private.home_role(p_home) in ('OWNER','ADMIN','MEMBER')
  group by e.currency_code, e.expense_kind
  order by e.currency_code, e.expense_kind
$$;

revoke all on function
  public.save_expense(uuid,uuid,uuid,text,char,date,text,text,uuid,bigint,uuid),
  public.delete_expense(uuid,uuid,bigint),
  public.list_expenses(uuid,uuid,date,date),
  public.expense_totals(uuid,date,date) from public, anon;
grant execute on function
  public.save_expense(uuid,uuid,uuid,text,char,date,text,text,uuid,bigint,uuid),
  public.delete_expense(uuid,uuid,bigint),
  public.list_expenses(uuid,uuid,date,date),
  public.expense_totals(uuid,date,date) to authenticated;
commit;
