import BankTripleReceipt

namespace Program.BankOutcome
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire OwnerAdmission OwnerEntry
variable {s t : SvmState} {p len : Ptr} {a b d : SerializedAccSpec}
    {r : Runtime} {xs : List SerializedAccSpec} {i : Nat}

open BankTriple BankTripleReceipt BankLinked

abbrev clock (s : SvmState) : RiskWire.Clock := ⟨s.slot.toNat,s.unixTimestamp.toBitVec.toInt⟩

def Agreed (s : SvmState) (p : Ptr) (a b d : SerializedAccSpec) (len : Ptr)
    (r : Runtime) (initialized : Prop) :=
  Agrees s p a b d len r ∧
  (initialized → OwnerTriple.Matches s p [a,b,d] r (clock s) (owner s p a b d) (margin s p a b d)
    (target s p a b d) (message s p [a,b,d] len) (Owner.entry p s))

abbrev Child (s : SvmState) (p : Ptr) (a b d : SerializedAccSpec) (r : Runtime) :=
  OwnerThree.Initialized r (owner s p a b d) (margin s p a b d) (target s p a b d)

abbrev Send (s : SvmState) (p : Ptr) (a b d : SerializedAccSpec) (r : Runtime) :=
  OwnerSend.Initialized r (owner s p a b d) (margin s p a b d) (target s p a b d)

theorem close (h : Input s p a b d 8 r) (size : d.dataLen.toNat = 157)
    (room : 224 ≤ s.stackSp.toNat) (service : ChildService s p a b d 8 r)
    (tag : message s p [a,b,d] 8 = OwnerClose.tag) :
    Agreed s p a b d 8 r (Child s p a b d r) := by
  refine ⟨BankLinked.close h size room service tag,?_⟩
  intro init
  have link := child h size room service
  rw [tag] at link ⊢
  exact OwnerCloseSpec.receipt link OwnerCloseSpec.request init _

theorem move (h : Input s p a b d 17 r) (size : d.dataLen.toNat = 157)
    (room : 240+224 < s.stackSp.toNat) (aligned : s.stackSp.toNat % 8 = 0)
    (service : ChildService s p a b d 17 r)
    (tag : (message s p [a,b,d] 17).take 8 = [32,128,119,131,82,186,232,187])
    (direction : read (message s p [a,b,d] 17) 16 1 ≤ 1) :
    Agreed s p a b d 17 r (Child s p a b d r) :=
  ⟨BankLinked.move h size room aligned service tag direction,
    OwnerMove.receipt (child h size (by omega) service)
      ⟨tag,(view h).length,direction⟩ (layout h room aligned)⟩

theorem send (h : Input s p a b d 16 r) (size : d.dataLen.toNat = 1698)
    (room : 240+208 < s.stackSp.toNat) (aligned : s.stackSp.toNat % 8 = 0)
    (service : MarginService s p a b d 16 r)
    (tag : (message s p [a,b,d] 16).take 8 = [165,37,22,127,153,115,111,40]) :
    Agreed s p a b d 16 r (Send s p a b d r) :=
  ⟨BankLinked.send h size room aligned service tag,
    OwnerSend.receipt ⟨view h,List.take_of_length_le (by rw [(view h).length];decide),
      by decide,tag,(length ..).trans size,by omega,signerKey h,service⟩
      (layout h room aligned)⟩

variable {initialized : Prop} (agreement : Agreed s p a b d len r initialized)
include agreement

theorem rejected :
    (Membership.dispatch r (clock s) (message s p [a,b,d] len)
      [owner s p a b d,margin s p a b d,target s p a b d] = none) ↔
    ∃ code scratch, Owner.entry p s = .err code scratch ∧ OwnerReceipt.visible s (Owner.entry p s) = s := by
  have yes := agreement.1.1
  constructor
  · intro no
    cases op : Owner.entry p s with
    | err code scratch => exact ⟨code,scratch,rfl,rfl⟩
    | ok u t =>
      cases u
      obtain ⟨z,rule⟩ := yes.mp ⟨t,op⟩
      have dispatch := (OwnerContract.dispatch_iff ..).mpr rule
      have impossible := no.symm.trans dispatch
      contradiction
  · rintro ⟨_,_,err,_⟩
    cases dispatch : Membership.dispatch r (clock s) (message s p [a,b,d] len)
      [owner s p a b d,margin s p a b d,target s p a b d] with
    | none => rfl
    | some z =>
      obtain ⟨_,op⟩ := yes.mpr ⟨z,(OwnerContract.dispatch_iff ..).mp dispatch⟩
      rw [err] at op
      contradiction

theorem diagnostic (init : initialized) {code : Ptr} (err : Owner.entry p s = .err code t) :
    OwnerFault.first (OwnerFault.checks r (clock s) (message s p [a,b,d] len)
      [owner s p a b d,margin s p a b d,target s p a b d]) = some (.custom code.toNat) ∧
    OwnerEvents.traceOf t = OwnerEvents.traceOf s := by
  have check := agreement.2 init
  rw [err] at check
  exact ⟨check.1.symm,check.2.2.2⟩

end Program.BankOutcome
