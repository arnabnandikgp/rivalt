import LaneEndLevel

namespace Program.LaneEndMovementFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndRule Governance
variable {budget : Raw} {y : State} {prior seq : Nat} {ledger : LaneEndCredit.Ledger} {k : Bool}
    (ok : settle (initial budget ma lane pos prior seq ledger) k = some y)
open FundBuffer LaneEndBudgetFields LaneEndField
variable {m l p b : Ptr}

theorem word {a : Raw} {i n : Nat} (im : Source s m a.data) (fit : i+8 ≤ a.data.length)
    (value : read a.data i 8 = n) :
    OwnerEmit.Field s (m+UInt64.ofNat i) (UInt64.ofNat n) := by
  have above := im.above
  have full := im.image.fits
  have plus : (m+UInt64.ofNat i).toNat = m.toNat+i := u64_add_ofNat_toNat_noWrap (by omega)
  refine ⟨by omega,by omega,?_⟩
  rw [← value,← read64 im.image i fit,UInt64.ofNat_toNat]

theorem identity {a : Raw} {i : Nat} (im : Source s m a.data)
    (fit : i+32 ≤ a.data.length) :
    Address.Stored s (m+UInt64.ofNat i) (key a i) := by
  have part := im.part i 32 fit
  refine ⟨part.above,?_⟩
  change BytesAt s _ (asBytes (key a i))
  rw [← keyField fit]
  exact part.image

include ok in
theorem bound : y.money.root < 2^64 := by
  obtain ⟨_,_,_,z,rfl⟩ := decision.mp ok
  have g := (LaneEndMoney.decision.mp z).1
  simp only [LaneEndMoney.ready,Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq,decide_eq_true_eq] at g
  rw [changed]
  simp only [(LaneEndMoney.conserved z).2.1]
  rcases g.2 with ⟨a,c⟩|h
  · rw [a,c,Nat.add_zero]
    exact OwnerDelegate.readBound ma.data 83 8
  · exact Nat.lt_of_le_of_lt h (by decide)

include ok in
theorem values (sz : ma.data.length = 1698) :
    read (writeMargin ma y).data 101 8 = y.marginSeq ∧
    read (writeMargin ma y).data 83 8 = y.money.root := by
  have a : 83+8 ≤ ma.data.length := by omega
  have h : 99+2 ≤ (set ma 83 8 y.money.root).data.length := by rw [len a];omega
  have c : 101+8 ≤ (set (set ma 83 8 y.money.root) 99 2 y.children).data.length :=
    by rw [len h,len a];omega
  rw [writeMargin,store c (checked ok).2.2.2.1,same c (.inl (by decide)),
    same h (.inl (by decide)),store a (bound ok)]
  exact ⟨rfl,rfl⟩

def record (slot : Ptr) (ma pos : Raw) (x y : State) : CashEntry.Movement :=
  ⟨7,key ma 10,slot,UInt64.ofNat y.marginSeq,2,key ma 42,pos.account.key,ma.account.key,
    UInt64.ofNat x.money.lane,0,UInt64.ofNat y.money.root⟩

end Program.LaneEndMovementFields
