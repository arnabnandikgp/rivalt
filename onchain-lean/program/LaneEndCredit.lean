import FirmEnrollComplete

namespace Program.LaneEndCredit
open Venue Wire CashAccounts CashWire
/- Only a whole-atom carry reclassifies already funded settlement
cash as active. A zero fraction does not need a residual account. -/

abbrev unit : Nat := 1000000000000
abbrev limit : Nat := 1000000000000000

structure Ledger where
  active : Nat
  fees : Nat
  settlement : Nat
  sequence : Nat
  deriving DecidableEq

def total (l : Ledger) := l.active+l.fees+l.settlement

def pay (l : Ledger) (n : Nat) : Option Ledger := do
  if n = 0 then return l
  guard (total l ≤ limit && n ≤ l.settlement && l.sequence+1 < 2^64)
  return {l with active := l.active+n, settlement := l.settlement-n, sequence := l.sequence+1}

def carry (prior fraction : Nat) := (prior+fraction)/unit
def retained (prior fraction : Nat) := (prior+fraction)%unit

theorem split (prior fraction : Nat) :
    unit * carry prior fraction + retained prior fraction = prior + fraction ∧
    retained prior fraction < unit := by
  exact ⟨Nat.div_add_mod _ _,Nat.mod_lt _ (by decide)⟩

theorem threshold {prior fraction : Nat} (a : prior < unit) (b : fraction < unit) :
    carry prior fraction = (if prior + fraction < unit then 0 else 1) := by
  unfold carry unit
  unfold unit at a b
  split <;> omega

theorem machine {prior fraction : Nat} (a : prior < unit) (b : fraction < 2^64) :
    carry prior fraction < 2^64 ∧ retained prior fraction < 2^64 ∧
      prior+fraction < 2^65 ∧ fraction ≤ limit*unit := by
  have hi := (split prior fraction).2
  unfold carry limit unit
  unfold unit at a hi
  omega

variable {l next : Ledger} {n : Nat}

theorem decision : pay l n = some next ↔
    (n = 0 ∧ next = l) ∨
    (0 < n ∧ total l ≤ limit ∧ n ≤ l.settlement ∧ l.sequence+1 < 2^64 ∧
      next = {l with active := l.active+n, settlement := l.settlement-n, sequence := l.sequence+1}) := by
  by_cases zero : n = 0
  · simp [pay,zero];exact eq_comm
  · simp [pay,zero,guard,Option.bind_eq_some_iff,Nat.pos_of_ne_zero zero,and_assoc]
    grind

theorem conserved (ok : pay l n = some next) :
    total next = total l ∧ next.fees = l.fees ∧ next.active = l.active+n ∧
    next.settlement+n = l.settlement ∧ next.sequence = l.sequence + (if n = 0 then 0 else 1) := by
  rcases decision.mp ok with ⟨rfl,rfl⟩|⟨pos,_,space,_,rfl⟩
  · simp
  · simp [total,Nat.ne_of_gt pos]
    omega

theorem bounded (ok : pay l n = some next) (pos : 0 < n) :
    next.active ≤ limit ∧ next.settlement ≤ limit ∧ next.sequence < 2^64 := by
  rcases decision.mp ok with ⟨rfl,_⟩|⟨_,budget,space,seq,rfl⟩
  · omega
  · unfold total at budget
    dsimp only
    omega

end Program.LaneEndCredit
