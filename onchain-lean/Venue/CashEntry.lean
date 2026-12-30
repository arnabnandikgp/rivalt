import Venue.CashAccounts

/-! Scalar stage of cash_transfer in the unified profile. After a cross
withdrawal's portfolio work, use the updated balances and prior log prefix.
Only a committed result publishes the new state and its movement record. -/
namespace Venue.CashEntry
open CashAccounts

structure Balances where
  funds : Custody.State
  wallet : UInt64
  ledgerSeq : UInt64
  marginSeq : UInt64

structure Call where
  program : Key
  source : Key
  mint : Key
  destination : Key
  authority : Key
  signer : Option (Seed × UInt8)
  amount : UInt64
  decimals : UInt8

structure Movement where
  schema : UInt8
  domain : Key
  slot : UInt64
  sequence : UInt64
  kind : UInt8
  owner : Key
  source : Key
  destination : Key
  amount : UInt64
  sourceAfter : UInt64
  destinationAfter : UInt64

def request (c : Context) (n : UInt64) (w : Bool) : Call :=
  if w then
    ⟨c.tokenProgram, c.vault.account.key, c.mint.key, c.wallet.account.key,
      c.authority, some (.vaultAuth c.domainId 0, c.signerBump), n, 6⟩
  else
    ⟨c.tokenProgram, c.wallet.account.key, c.mint.key, c.vault.account.key,
      c.owner, none, n, 6⟩

def event (c : Context) (slot n : UInt64) (w : Bool) (t : Balances) : Movement :=
  if w then
    ⟨7, c.domain.key, slot, t.marginSeq, 1, c.owner, c.margin.key,
      c.wallet.account.key, n, t.funds.cash, t.wallet⟩
  else
    ⟨7, c.domain.key, slot, t.marginSeq, 0, c.owner, c.wallet.account.key,
      c.margin.key, n, t.wallet, t.funds.cash⟩

/-- Expected classic SPL amounts (wallet, vault) for an ordinary transfer.
Frozen accounts, authorization failures and external call errors are separate. -/
def token (s : Balances) (n : UInt64) (w : Bool) : Option (UInt64 × UInt64) :=
  if w then (Transfer.move Custody.largest s.funds.vault s.wallet n).map Prod.swap
  else Transfer.move Custody.largest s.wallet s.funds.vault n

theorem token_iff {s : Balances} {n wallet vault : UInt64} {w : Bool} :
    token s n w = some (wallet, vault) ↔
      0 < n.toNat ∧ (wallet.toNat : Int) = s.wallet.toNat - Custody.delta n w ∧
      (vault.toNat : Int) = s.funds.vault.toNat + Custody.delta n w := by
  have hm : Custody.largest.toNat = 18446744073709551615 := rfl
  have := s.wallet.toNat_lt
  have := s.funds.vault.toNat_lt
  have := wallet.toNat_lt
  have := vault.toNat_lt
  cases w
  · simp only [token, Bool.false_eq_true, ite_false, Transfer.move_iff, Custody.delta]
    omega
  · have swap (x : Option (UInt64 × UInt64)) :
        x.map Prod.swap = some (wallet, vault) ↔ x = some (vault, wallet) := by
      cases x <;> simp [Prod.ext_iff, and_comm]
    simp only [token, ite_true, swap, Transfer.move_iff, Custody.delta]
    omega

/-- External conditions outside scalar accounting. A successful reply supplies
balances after the runtime has revalidated both token accounts. -/
structure Response where
  reloaded : Option (UInt64 × UInt64)
  clock : Option UInt64

def finish (s : Balances) (n : UInt64) (w : Bool) (fetch : Unit → Response) :
    Option (Balances × UInt64) := do
  let funds ← Custody.plan s.funds n w
  let reply := fetch ()
  let (wallet, vault) ← reply.reloaded
  guard (vault == funds.vault)
  let ledgerSeq ← Transfer.next s.ledgerSeq
  let marginSeq ← Transfer.next s.marginSeq
  let slot ← reply.clock
  return (⟨funds, wallet, ledgerSeq, marginSeq⟩, slot)

theorem finish_iff {s t : Balances} {n slot : UInt64} {w : Bool} {fetch : Unit → Response} :
    finish s n w fetch = some (t, slot) ↔
      Rivalt.Cash.move (Custody.project s.funds) (Custody.delta n w) =
        some (Custody.project t.funds) ∧
      t.funds.fees = s.funds.fees ∧ t.funds.settlement = s.funds.settlement ∧
      (fetch ()).reloaded = some (t.wallet, t.funds.vault) ∧
      t.ledgerSeq.toNat = s.ledgerSeq.toNat + 1 ∧ t.marginSeq.toNat = s.marginSeq.toNat + 1 ∧
      (fetch ()).clock = some slot := by
  obtain ⟨f, wallet, ledgerSeq, marginSeq⟩ := t
  simp [finish, guard, Option.bind_eq_some_iff, Prod.exists]
  constructor
  · rintro ⟨_, hp, _, _, hr, rfl, _, hl, _, hm, hc, rfl, rfl, rfl, rfl⟩
    obtain ⟨move, fees, settlement⟩ := Custody.plan_iff.mp hp
    exact ⟨move, fees, settlement, hr, Transfer.next_iff.mp hl, Transfer.next_iff.mp hm, hc⟩
  · rintro ⟨move, fees, settlement, hr, hl, hm, hc⟩
    exact ⟨f, Custody.plan_iff.mpr ⟨move, fees, settlement⟩, wallet, f.vault, hr, rfl,
      ledgerSeq, Transfer.next_iff.mpr hl, marginSeq, Transfer.next_iff.mpr hm,
      hc, rfl, rfl, rfl, rfl⟩

/-- A pure call model. Nothing is published when a later check fails. -/
def execute (r : Runtime) (c : Context) (s : Balances) (n : UInt64) (w : Bool)
    (host : Call → Response) : Option (Balances × UInt64) :=
  if check r c then finish s n w (fun _ => host (request c n w)) else none

/-- Independent postconditions for the classic token success path. -/
def effects (s t : Balances) (n : UInt64) (w : Bool) : Prop :=
  let d := Custody.delta n w
  Rivalt.Cash.move (Custody.project s.funds) d = some (Custody.project t.funds) ∧
  t.funds.fees = s.funds.fees ∧ t.funds.settlement = s.funds.settlement ∧
  0 < n.toNat ∧ (t.wallet.toNat : Int) = s.wallet.toNat - d ∧
  (t.funds.vault.toNat : Int) = s.funds.vault.toNat + d ∧
  t.ledgerSeq.toNat = s.ledgerSeq.toNat + 1 ∧ t.marginSeq.toNat = s.marginSeq.toNat + 1

theorem execute_iff {r : Runtime} {c : Context} {s t : Balances} {n slot : UInt64}
    {w : Bool} {host : Call → Response}
    (spl : (host (request c n w)).reloaded = token s n w) :
    execute r c s n w host = some (t, slot) ↔
      authorized r c ∧ effects s t n w ∧ (host (request c n w)).clock = some slot := by
  simp [execute, finish_iff, effects, spl, token_iff, check_iff, and_assoc]

theorem conserved {s t : Balances} {n : UInt64} {w : Bool} (h : effects s t n w) :
    s.wallet.toNat + s.funds.vault.toNat = t.wallet.toNat + t.funds.vault.toNat ∧
    s.wallet.toNat + s.funds.cash.toNat = t.wallet.toNat + t.funds.cash.toNat ∧
    s.funds.active.toNat - s.funds.cash.toNat = t.funds.active.toNat - t.funds.cash.toNat ∧
    s.funds.vault.toNat - s.funds.active.toNat = t.funds.vault.toNat - t.funds.active.toNat ∧
    Custody.backed t.funds = true := by
  obtain ⟨hm, _, _, _, hw, hv, _, _⟩ := h
  obtain ⟨hr, ha, _, hs, _⟩ := Rivalt.Cash.externalCash hm
  refine ⟨?_, ?_, ?_, ?_, (Custody.backed_iff t.funds).mpr hr⟩
  all_goals simp only [Custody.project] at ha hs
  all_goals omega

/-- Preserve unrelated state and previous committed logs. The caller supplies
the pre-instruction state, including for a failed post-collection withdrawal. -/
structure Ledger (α : Type) where
  balances : Balances
  other : α
  events : List Movement

def publish {α : Type} (before : Ledger α) (c : Context) (n : UInt64) (w : Bool)
    (result : Option (Balances × UInt64)) : Ledger α :=
  match result with
  | none => before
  | some (t, slot) =>
    { before with balances := t, events := before.events ++ [event c slot n w t] }

theorem rollback {α : Type} (before : Ledger α) (r : Runtime) (c : Context)
    (s : Balances) (n : UInt64) (w : Bool) (host : Call → Response)
    (failed : ¬ authorized r c ∨ Custody.plan s.funds n w = none ∨
      (host (request c n w)).reloaded = none ∨ s.marginSeq = Custody.largest ∨
      s.ledgerSeq = Custody.largest ∨ (host (request c n w)).clock = none) :
    publish before c n w (execute r c s n w host) = before := by
  cases he : execute r c s n w host with
  | none => rfl
  | some pair =>
    obtain ⟨t, slot⟩ := pair
    unfold execute at he
    split at he
    · rename_i hc
      have auth := (check_iff r c).mp hc
      obtain ⟨a, b, d, e, l, m, k⟩ := finish_iff.mp he
      have hp := Custody.plan_iff.mpr ⟨a,b,d⟩
      have hl := Transfer.next_iff.mpr l
      have hm := Transfer.next_iff.mpr m
      rcases failed with h|h|h|h|h|h <;> simp_all [Transfer.next]
    · contradiction

end Venue.CashEntry
