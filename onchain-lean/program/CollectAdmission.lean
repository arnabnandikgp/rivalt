import CollectBudget

namespace Program.CollectAdmission
open LeanSVM Venue Portfolio CollectCeiling CollectBudget WideMemory

/-! At the boundary between the two passes only the exact totals
and row validity are inputs. No rounded charge is assumed. -/
structure Totals (s : SvmState) (ctx : Ptr) (xs : List Row) : Prop where
  count : xs.length ≤ 16
  order : xs.Pairwise (fun x y => x.market < y.market)
  validRows : ∀ x ∈ xs, valid x = true
  due : (value s (ctx+80) : Int) = debt xs
  risk : (value s (ctx+96) : Int) * quantum = (xs.map requirement).sum
  loss : (value s (ctx+112) : Int) = -Rivalt.Risk.losses (claims xs)

def debit (s : SvmState) (ctx : Ptr) := charge (value s (ctx+80)) 1000000000000
def required (s : SvmState) (ctx : Ptr) := charge (value s (ctx+96)) 10000000000
def adverse (s : SvmState) (ctx : Ptr) := charge (value s (ctx+112)) 1000000000000

variable {s : SvmState} {ctx : Ptr} {xs : List Row}

theorem charges (h : Totals s ctx xs) :
    (debit s ctx : Int) = Rivalt.Cash.atoms (debt xs) ∧
    (required s ctx : Int) = initial xs ∧
    (adverse s ctx : Int) = -(Rivalt.Risk.losses (claims xs) / unit) := by
  unfold debit required adverse initial
  rw [(whole _).1,margin,(whole _).2,h.due,h.risk,h.loss,Int.neg_neg]
  exact ⟨rfl,rfl,rfl⟩

theorem program (s : SvmState) (ctx cash held amount : Ptr) :
    Collect.admit ctx cash held amount s =
      if Enough cash held amount (debit s ctx) (required s ctx) (adverse s ctx) then
        .ok (UInt64.ofNat (cash.toNat-debit s ctx)) s else .err 6012 s := by
  exact result s ctx cash held amount _ _ _ (CollectCeiling.read _ _ _ (by decide) (by decide))
    (CollectCeiling.read _ _ _ (by decide) (by decide))
    (CollectCeiling.read _ _ _ (by decide) (by decide))

theorem planned (h : Totals s ctx xs) (cash held amount : Ptr) (a : Int) (rows : List Collection) :
    plan cash.toNat held.toNat amount.toNat xs = some (a,rows) ↔
      Enough cash held amount (debit s ctx) (required s ctx) (adverse s ctx) ∧
      a = (cash.toNat : Int) - debit s ctx ∧ rows = collections xs := by
  obtain ⟨x,y,z⟩ := charges h
  rw [admission]
  unfold capacity Enough Rivalt.Cash.cap Rivalt.Pilot.cap
  constructor
  · rintro ⟨hc,_,ha,_,_,_,limit,eq,out⟩
    exact ⟨⟨by omega,by omega,by omega⟩,by omega,out⟩
  · rintro ⟨⟨hc,ha,limit⟩,eq,out⟩
    exact ⟨by omega,by omega,by omega,h.count,h.order,h.validRows,by omega,by omega,out⟩

theorem decision (h : Totals s ctx xs) (cash held amount : Ptr) :
    Collect.admit ctx cash held amount s =
      match plan cash.toNat held.toNat amount.toNat xs with
      | none => .err 6012 s
      | some (a,_) => .ok (UInt64.ofNat a.toNat) s := by
  rw [program]
  cases op : plan cash.toNat held.toNat amount.toNat xs with
  | none =>
    have no : ¬ Enough cash held amount (debit s ctx) (required s ctx) (adverse s ctx) := by
      intro yes
      have claimed := (planned h cash held amount _ _).mpr ⟨yes,rfl,rfl⟩
      rw [op] at claimed
      contradiction
    rw [ite_eq_right no]
  | some pair =>
    obtain ⟨a,rows⟩ := pair
    obtain ⟨yes,eq,_⟩ := (planned h cash held amount a rows).mp op
    rw [ite_eq_left yes]
    have post : a.toNat = cash.toNat - debit s ctx := by omega
    simp only [post]

end Program.CollectAdmission
