import FlatDefaultBacking
import FlatDefaultCapacity
import FlatDefaultOffer

namespace Program.FlatDefaultReserve
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open FlatDefaultData (Data Width)
open FlatDefaultDebt (low high)
open FlatDefaultBudget (grossWord charges residues)
open FlatDefaultOffer (plan close)
open SweepFeesEligible (load requireStep)
open WideValue (join)

abbrev atom (b : Bundle) := UInt64.ofNat (draw b)
abbrev returned (b : Bundle) := UInt64.ofNat (refund b)
abbrev difference (b : Bundle) := atom b - returned b

def finish (q : Slots) (b : Bundle) :=
  close q (atom b) (returned b) (low b) (high b) (UInt64.ofNat (allocated b))
    (UInt64.ofNat (gross b)) (UInt64.ofNat (pending b))

theorem refundWords {n : Ptr} (eq : n.toNat = owed b) :
    n / FlatDefaultPlan.scale = returned b ∧ n % FlatDefaultPlan.scale = UInt64.ofNat (pending b) := by
  have first : (n/FlatDefaultPlan.scale).toNat = refund b := by
    rw [UInt64.toNat_div,eq]
    rfl
  have last : (n%FlatDefaultPlan.scale).toNat = pending b := by
    rw [UInt64.toNat_mod,eq]
    rfl
  exact ⟨UInt64.ofNat_toNat.symm.trans (congrArg UInt64.ofNat first),
    UInt64.ofNat_toNat.symm.trans (congrArg UInt64.ofNat last)⟩

theorem asWord {x : Ptr} {m : Nat} (h : x.toNat = m) : x = UInt64.ofNat m :=
  UInt64.ofNat_toNat.symm.trans (congrArg UInt64.ofNat h)

theorem amounts (im : Data s q msg b) (w : Width b)
    (enc : join (low b) (high b) = face b) (max : face b ≤ cap*scale)
    (bounds : capacity b) :
    let n := FlatDefaultPlan.owed (low b) (high b) (s.readU64 (dataPtr q.j+132))
    n / FlatDefaultPlan.scale = returned b ∧ n % FlatDefaultPlan.scale = UInt64.ofNat (pending b) := by
  have sz := w.j
  have prior := FlatDefaultDebt.wide (a:=b.j.raw) im.j.bytes 132 (by omega)
  have clean := (FlatDefaultLimits.room (x:=word b.j.raw 132) (y:=word b.j.raw 140)
      (by rw [prior];exact bounds.1)).1
  have read : s.readU64 (dataPtr q.j+132) = word b.j.raw 132 := OwnerRead.wordAt im.j.bytes 132 (by omega)
  dsimp only
  rw [read]
  exact refundWords (FlatDefaultDebt.leftover enc max bounds.1 clean prior)

theorem charged (im : Data s q msg b) (w : Width b) {v : Ptr} (h : v.toNat = draw b)
    {g : Ptr} : FlatDefaultPlan.budget (dataPtr q.risk) (dataPtr q.i) (dataPtr q.v) (dataPtr q.j) v s =
        .ok g t ↔ budget b ∧ g = UInt64.ofNat (gross b) ∧ t = s := by
  rw [FlatDefaultBacking.budgetChecked im w h]
  apply and_congr_right
  intro ok
  rw [asWord (FlatDefaultBudget.grossFit ok h)]

theorem proposed (im : Data s q msg b) (w : Width b) (valid : valid b) :
    plan q (low b) (high b) s = .ok () t ↔ accounting b ∧ finish q b s = .ok () t := by
  have enc := FlatDefaultDebt.encodedDebt im.ip.bytes w.ip
  rw [plan,requireStep,FlatDefaultDebt.positive enc valid]
  simp only [bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨debt,total,_,a,_,test,g,_,c,_,d,r,_,read,op⟩
    obtain ⟨prior,balance,rfl⟩ := (FlatDefaultBacking.backingChecked im w).mp a
    have joined := FlatDefaultDebt.exactDebt enc valid debt
    obtain ⟨limit,rfl⟩ := (require_ok_iff ..).mp test
    have small := (FlatDefaultDebt.capDebt joined).mp limit
    have size := FlatDefaultDebt.atomCount joined small
    obtain ⟨ok,rfl,rfl⟩ := (charged im w size).mp c
    obtain ⟨fits,rfl⟩ := (FlatDefaultCapacity.capacityChecked im w size ok).mp d
    obtain ⟨rfl,rfl⟩ := SvmStep.ok.inj read
    obtain ⟨left,right⟩ := amounts im w joined small fits
    rw [left,right,asWord balance,asWord size] at op
    exact ⟨⟨debt,prior,small,ok,fits⟩,op⟩
  · rintro ⟨⟨debt,prior,small,ok,fits⟩,op⟩
    have joined := FlatDefaultDebt.exactDebt enc valid debt
    have size := FlatDefaultDebt.atomCount joined small
    obtain ⟨left,right⟩ := amounts im w joined small fits
    have total : (UInt64.ofNat (allocated b)).toNat = allocated b := by
      rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (Nat.lt_of_le_of_lt prior.2.2.1 (by decide : cap < 2^64))]
    refine ⟨debt,_,_,(FlatDefaultBacking.backingChecked im w).mpr ⟨prior,total,rfl⟩,
      _,(require_ok_iff ..).mpr ⟨(FlatDefaultDebt.capDebt joined).mpr small,rfl⟩,
      _,_,(charged im w size).mpr ⟨ok,rfl,rfl⟩,_,(FlatDefaultCapacity.capacityChecked im w size ok).mpr
        ⟨fits,rfl⟩,_,_,RouteRule.wordLoad ..,?_⟩
    rw [left,right,asWord size]
    exact op

end Program.FlatDefaultReserve
