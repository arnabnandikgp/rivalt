import BankCashDecision

namespace Program.BankCashHost
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
open CashEntry CashPlan
variable {b : Balances}
open BankCashAdmission CashEffects
open BankCashTerms

def op (w : Bool) : Engine.Entry :=
  ⟨CashDecoded.tag w,if w then "withdraw" else "deposit",.cash⟩

theorem inventory (w : Bool) : op w ∈ Engine.table := by
  cases w <;> simp [op,CashDecoded.tag,Engine.table]

theorem nine (s : SvmState) (p : Ptr) (cnt : xs.length = 9) :
    records s p xs = rows (dataRows s p xs) := by
  rw [records,cnt]
  rfl

theorem dispatched (i : Engine.Inputs) (tag : Selector s p xs len w)
    (host : i.host = CashHost.host s.slot) (cnt : xs.length = 9)
    (wide : 16 ≤ len.toNat) (direct : CashWitness.Direct (dataRows s p xs).m w) :
    let a := CashHost.run i.env.runtime (dataRows s p xs) (args s p xs len) s.slot
    Engine.dispatch i (BankWire.message s p xs len) (records s p xs) =
      ⟨!a.log.toList.isEmpty,a.post,a.log.toList,a.call⟩ := by
  rw [Engine.exclusive _ _ _ (inventory w) tag.symm,nine _ _ cnt]
  simp only [op,Engine.run,host]
  rw [CashHost.dispatch (BankCashWire.request tag wide) _ _ _ direct]

theorem settled (i : Engine.Inputs) (tag : Selector s p xs len w)
    (host : i.host = CashHost.host s.slot)
    (req : Request s p xs len i.env.runtime keys w)
    (out : Output s post p xs len i.env.runtime w) :
    ∃ b, Terms i.env.runtime (dataRows s p xs) (units s p xs len) w b ∧
      Engine.dispatch i (BankWire.message s p xs len) (records s p xs) =
        ⟨true,records post p xs,[CashHost.log (dataRows s p xs) (units s p xs len) s.slot w b],
          some (CashEntry.request (context (dataRows s p xs)) (units s p xs len) w)⟩ := by
  obtain ⟨cnt,wide,_,_,direct,_⟩ := req
  obtain ⟨_,b,a,_,_,rowsEq,receipt⟩ := out
  refine ⟨b,a,?_⟩
  rw [dispatched i tag host cnt wide direct]
  rw [receipt,rowsEq]
  rfl

end Program.BankCashHost
