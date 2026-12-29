import BankReleaseMember

namespace Program.BankReleaseClass
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseBoot BankReleaseSite
open BankReleasePrepare TickMemberRead
variable {ctx width n : Ptr} {e : Governance.Env} {addr : RiskWire.Keys}
    {v : Portfolio.Row} {a : Accounts} {b : ReleaseRoute.Slots} {z : SvmState}

open BankReleaseMember TickMemberTag
open scoped Classical

def Backed (a : Accounts) :=
  Wire.read a.pos.data 149 8 < 10^12 ∧
    (word a.pos 45).toNat*10^12 + Wire.read a.pos.data 149 8 ≤ 10^27

def Allowed (a : Accounts) (v : Portfolio.Row) :=
  Backed a ∧ TickMemberImage.LocationOK v.leg (word a.pos 45) (word a.pos 149)
    (stride a) (orders a.pos) ∧ Current a v

def Active (a : Accounts) (v : Portfolio.Row) := orders a.pos = false ∧ v.leg.q ≠ 0

abbrev old (p : Ptr) (xs : List SerializedAccSpec) (ctx : Ptr) :=
  Tick.before ctx (recAt p xs) (pp p xs) (riskAt p xs)

abbrev make (p : Ptr) (xs : List SerializedAccSpec) (ctx : Ptr) (a : Accounts) :=
  TickBefore.make ctx (pp p xs) (word a.pos 45) (stride a)

abbrev Image (u z : SvmState) (ctx : Ptr) (a : Accounts) (v : Portfolio.Row) :=
  TickMemberImage.Image u z (ctx+240) (word a.pos 45) (word a.pos 149) (stride a) v.leg (orders a.pos)

variable (h : Member u p xs ctx a v)
include h

theorem funded : TickMemberFunds.allowed (word a.pos 45) (word a.pos 149) ↔ Backed a := by
  have bytes := h.inputs.pos.bytes
  have endAt : 149+8 ≤ a.pos.data.length := by rw [h.inputs.pos.size];decide
  have fraction : (word a.pos 149).toNat = Wire.read a.pos.data 149 8 :=
    (congrArg UInt64.toNat (OwnerRead.wordAt bytes 149 endAt)).symm.trans
      (OwnerImage.read64 bytes 149 endAt)
  rw [TickMemberFunds.allowed,TickMemberFunds.funds,fraction]
  rfl

theorem built (step : make p xs ctx a u = .ok () z) : Image u z ctx a v :=
  (TickMemberImage.decision (original h.inputs.pos h.inputs.widthOk) _).2.2.1 z step

theorem prior :
    old p xs ctx u = .ok () post ↔ Allowed a v ∧ ∃ z, make p xs ctx a u = .ok () z ∧
      Image u z ctx a v ∧ (if _ : Active a v then TickBefore.indexed ctx (recAt p xs) z
        else .ok () z) = .ok () post := by
  have indexed : TickMemberTag.tag v.leg (orders a.pos) = 1 ↔ Active a v :=
    TickMemberTag.indexed _ _
  have possible := (TickMemberImage.decision (original h.inputs.pos h.inputs.widthOk)
    (word a.pos 45)).2.2.2
  rw [funded h] at possible
  rw [old,TickBefore.decision h.inputs,current h]
  constructor
  · rintro ⟨record,z,op,result⟩
    obtain ⟨funds,loc⟩ := possible.mp ⟨z,op⟩
    refine ⟨⟨funds,loc,record⟩,z,op,built h op,?_⟩
    by_cases live : Active a v
    · rw [dite_eq_left live];rw [ite_eq_left (indexed.mpr live)] at result;exact result
    · rw [dite_eq_right live];rw [ite_eq_right (mt indexed.mp live)] at result;exact result
  · rintro ⟨⟨_,_,record⟩,z,op,_,result⟩
    refine ⟨record,z,op,?_⟩
    by_cases live : Active a v
    · rw [ite_eq_left (indexed.mpr live)];rw [dite_eq_left live] at result;exact result
    · rw [ite_eq_right (mt indexed.mp live)];rw [dite_eq_right live] at result;exact result

theorem inactive (off : ¬Active a v) :
    (∃ z, old p xs ctx u = .ok () z) ↔ Allowed a v := by
  constructor
  · rintro ⟨_,ok⟩
    exact ((prior h).mp ok).1
  · intro yes
    have possible := (TickMemberImage.decision (original h.inputs.pos h.inputs.widthOk)
      (word a.pos 45)).2.2.2
    obtain ⟨z,op⟩ := possible.mpr ⟨(funded h).mpr yes.1,yes.2.1⟩
    exact ⟨z,(prior h).mpr ⟨yes,z,op,built h op,by rw [dite_eq_right off]⟩⟩

end Program.BankReleaseClass
