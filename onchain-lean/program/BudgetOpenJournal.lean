import BudgetOpenRent

namespace Program.BudgetOpenJournal
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts
open OrderRule (Row)
open BudgetOpenRule (Fixed charge cost commit result created proposed)
open BudgetOpenHeader (Slots slots)
open BudgetOpenStored (Written)
open BudgetOpenRent (settle)
open BankWire (message)
open CreateBank (funds)

variable {s t : SvmState} {p len : Ptr} {rt : StartRule.Runtime}
    {xs : List SerializedAccSpec} {env : Governance.Env} {rows : List Row}
    {q : Slots} {msg : Bytes} {f : Fixed} {b : UInt8}

/-- Model the final bank decision separately from instruction return.
A refusal discards the whole provisional journal in each projection. -/
def visible (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  (settle s (accPtr p xs 0) (BudgetOpen.entry p s)).getD s

def ledger (rt : StartRule.Runtime) (msg : Bytes) (rows : List Row) :=
  (commit rt msg rows).getD rows

/-- The destination keeps its prior balance above the rent minimum.
The initialized assignment is zero even when the destination already held SOL. -/
theorem balances (written : Written s t q rt msg f b) :
    funds t q.g + charge rt f = f.gov.funds.toNat ∧
    funds t q.y = max f.budget.funds.toNat (cost rt) ∧
    funds t q.g + funds t q.y = f.gov.funds.toNat + f.budget.funds.toNat ∧
    Wire.read (created f msg b) 60 8 = 0 ∧
    (UInt64.ofNat (f.gov.funds.toNat-charge rt f)).toNat = funds t q.g ∧
    (UInt64.ofNat (f.budget.funds.toNat+charge rt f)).toNat = funds t q.y := by
  have debit := written.debit
  have credit := written.credit
  have total := written.conserved
  have fit (a : Ptr) : funds t a < 2^64 := UInt64.toNat_lt _
  refine ⟨by omega,?_,total,written.fields.assigned,?_,?_⟩
  · unfold charge at credit
    omega
  · rw [UInt64.toNat_ofNat',← debit,Nat.mod_eq_of_lt (fit q.g)]
  · rw [UInt64.toNat_ofNat',Nat.add_comm,← credit,Nat.mod_eq_of_lt (fit q.y)]

variable (bank : BudgetOpenBank.Bank s p len xs env rt rows)
include bank

theorem committed (yes : settle s (accPtr p xs 0) (BudgetOpen.entry p s) = some t) :
    ∃ f n, rows = Fixed.list f [] ∧
      proposed rt (message s p xs len) f = some n ∧
      Written s t (slots p len xs) rt (message s p xs len) f n ∧
      commit rt (message s p xs len) rows = some (result rt (message s p xs len) f n) := by
  cases op : BudgetOpen.entry p s with
  | err code post => rw [op,settle] at yes;contradiction
  | ok r post =>
    cases r
    obtain ⟨f,n,eq,req,write,out⟩ := BudgetOpenRent.settled bank op
    rw [op,settle] at yes
    split at yes
    next enough =>
      cases yes
      exact ⟨f,n,eq,req,write,out.trans (ite_eq_left enough)⟩
    contradiction

theorem restored (no : commit rt (message s p xs len) rows = none) :
    visible s p xs = s ∧ ledger rt (message s p xs len) rows = rows := by
  rw [visible,(BudgetOpenRent.rollback bank).mp no,ledger,no]
  exact ⟨rfl,rfl⟩

/-- This also covers a successful instruction followed by a rent refusal. -/
theorem complete :
    let msg := message s p xs len
    let final := visible s p xs
    let journal := ledger rt msg rows
    (commit rt msg rows = none ∧ final = s ∧ journal = rows) ∨
    ∃ f n, rows = Fixed.list f [] ∧ proposed rt msg f = some n ∧
      commit rt msg rows = some journal ∧ journal = result rt msg f n ∧
      Written s final (slots p len xs) rt msg f n ∧
      funds final (accPtr p xs 0) + charge rt f = f.gov.funds.toNat ∧
      funds final (accPtr p xs 3) = max f.budget.funds.toNat (cost rt) ∧
      funds final (accPtr p xs 0) + funds final (accPtr p xs 3) =
        f.gov.funds.toNat + f.budget.funds.toNat ∧
      BudgetOpenFields.Fields (created f msg n) msg f.market.raw.account.key n := by
  cases bankStep : settle s (accPtr p xs 0) (BudgetOpen.entry p s) with
  | none =>
    have no := (BudgetOpenRent.rollback bank).mpr bankStep
    exact Or.inl ⟨no,restored bank no⟩
  | some t =>
    obtain ⟨f,n,eq,req,write,out⟩ := committed bank bankStep
    have final : visible s p xs = t := by rw [visible,bankStep];rfl
    have rowsEq : ledger rt (message s p xs len) rows = result rt (message s p xs len) f n := by
      rw [ledger,out];rfl
    dsimp only
    rw [final,rowsEq]
    obtain ⟨debit,credit,total,_⟩ := balances write
    exact Or.inr ⟨f,n,eq,req,out,rfl,write,debit,credit,total,write.fields⟩

end Program.BudgetOpenJournal
