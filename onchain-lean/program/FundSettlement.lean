import FundReason

namespace Program.FundSettlement
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire

/-! Separate the wait for grace from the arithmetic. A covered epoch
with a usable mark must finalize with its increment even after grace. -/
def why (cfg : Schedule) (covered : Nat) (fresh : Bool) :=
  FundReason.reason cfg.seconds covered fresh

def amount (cfg : Schedule) (price : Nat) (integral : Int) (covered : Nat) (fresh : Bool) : Quotient :=
  if why cfg covered fresh = 0 then increment cfg price integral covered else ⟨0,0,1⟩

def permitted (cfg : Schedule) (now stop covered : Nat) (fresh : Bool) :=
  why cfg covered fresh = 0 ∨ stop+cfg.grace ≤ now

def decision (s : Rivalt.Funding.Index) (cfg : Schedule) (price : Nat)
    (integral : Int) (covered : Nat) (fresh : Bool) : Decision :=
  let q := amount cfg price integral covered fresh
  ⟨⟨s.epoch+1,s.ticks+q.ticks⟩,(why cfg covered fresh).toUInt8,q⟩

theorem covered (cfg : Schedule) (n : Nat) (fresh : Bool) :
    why cfg n fresh = 0 ↔ 4*cfg.seconds ≤ 5*n ∧ fresh = true := by
  unfold why FundReason.reason
  split <;> cases fresh <;> simp <;> omega

theorem settle (s : Rivalt.Funding.Index) (cfg : Schedule) (epoch now stop price : Nat)
    (integral : Int) (n : Nat) (fresh : Bool) (out : Decision) :
    Epoch.settle s cfg epoch now stop price integral n fresh = some out ↔
      epoch = s.epoch ∧ stop ≤ now ∧ permitted cfg now stop n fresh ∧
        out = decision s cfg price integral n fresh := by
  by_cases no : epoch ≠ s.epoch ∨ now < stop
  · simp [Epoch.settle,Rivalt.Funding.finalize,no]
    omega
  · have eq : epoch = s.epoch := by omega
    have time : stop ≤ now := by omega
    by_cases sparse : 5*n < 4*cfg.seconds
    · have low := Nat.not_le.mpr sparse
      by_cases late : now < stop+cfg.grace <;>
        simp [Epoch.settle,Rivalt.Funding.finalize,Nat.not_lt.mpr time,eq,time,low,sparse,late,permitted,decision,
          why,FundReason.reason,amount,eq_comm] <;> grind
    · have enough := Nat.le_of_not_lt sparse
      cases fresh <;> by_cases late : now < stop+cfg.grace <;>
        simp [Epoch.settle,Rivalt.Funding.finalize,Nat.not_lt.mpr time,eq,time,enough,sparse,late,permitted,decision,
          why,FundReason.reason,amount,eq_comm] <;> grind

end Program.FundSettlement
