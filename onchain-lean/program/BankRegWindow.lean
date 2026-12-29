import BankRegSigned

namespace Program.BankRegWindow
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved GovernInput
open BankSetupSpace BankSetupRegion CreateBank BankSetupMap
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
    {keys : Nat → Key} {i j k used : Nat} {q n : Ptr} {w post : SvmState} {b : UInt8}

/- Account markers may be duplicates. The distance to the next marker
depends on the current stride even before uniqueness is known. -/
structure Window (s w : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (j : Nat) : Prop where
  stack : w.stackSp.toNat ≤ s.stackSp.toNat
  keep : ∀ k : Ptr, (accPtr p xs 1).toNat ≤ k.toNat →
    k.toNat < (accPtr p xs j).toNat → w.mem k = s.mem k
  id : Address.Stored w (OwnerPair.program p xs len) (program s p xs len)

variable (h : BankObserved.Input s p xs len)
include h

theorem order (le : i ≤ j) (hi : j ≤ xs.length) :
    (accPtr p xs i).toNat ≤ (accPtr p xs j).toNat := by
  induction le with
  | refl => exact Nat.le_refl _
  | @step j _ ih =>
    have prev := ih (by omega)
    have off := accOffsetNat_succ (show j < xs.length from hi)
    exact Nat.le_trans prev (by
      rw [h.wire.accPtr_toNat (Nat.le_of_lt hi),h.wire.accPtr_toNat (k := j+1) hi]
      omega)

theorem stride (idx : i < xs.length) (orig : (descriptor xs i).isDup = false) :
    (AccountView.dataPtr (accPtr p xs i)).toNat+10240 ≤ (accPtr p xs (i+1)).toNat := by
  have valid := BankDescriptor.valid h idx
  rw [ValidAccSlot,ite_eq_right (by simp [orig])] at valid
  have large : 88 + 10240 ≤ (descriptor xs i).stride.toNat := by
    have bound := (accStride_bounds _ valid.2.2.2.2.2.2.2.2).1
    rw [show ABI.maxPermittedDataIncrease.toNat = 10240 by rfl] at bound
    rw [SerializedAccSpec.stride,ite_eq_right (by simp [orig])]
    omega
  have next := accOffsetNat_succ idx
  rw [(List.getElem?_eq_some_iff.mp (BankTable.member idx)).choose_spec] at next
  rw [(BankSpan.bounds h.wire (BankTable.member idx) orig).data,
    h.wire.accPtr_toNat (Nat.le_of_lt idx),h.wire.accPtr_toNat (k := i+1) idx]
  omega

theorem afterCall (idx : j < xs.length) (later : 1 < j)
    (payer : (descriptor xs 0).isDup = false) (dst : (descriptor xs j).isDup = false)
    (size : n.toNat ≤ 10240)
    (stack : w.stackSp.toNat ≤ s.stackSp.toNat)
    (keep : ∀ k : Ptr, s.stackSp.toNat ≤ k.toNat →
      Outside (accPtr p xs 0) (accPtr p xs j) n k → w.mem k = s.mem k) : Window s w p xs len j := by
  have pay := BankLayout.slot h.wire (BankTable.member (i := 0) (by omega)) payer
  have dest := BankLayout.slot h.wire (BankTable.member idx) dst
  have endP := pay.2.2.1
  rw [show (0:Nat)+1 = 1 from rfl] at endP
  have fit := pay.2.2.2.2
  have low := h.low
  have start := pay.2.1
  have last := dest.2.2.2.1
  have cap := dest.2.2.2.2
  have coin : (accPtr p xs 0+ABI.accLamportsOffset).toNat = (accPtr p xs 0).toNat+72 :=
    u64_add_ofNat_toNat_noWrap (k := 72) (by omega)
  have owner : (AccountView.ownerPtr (accPtr p xs j)).toNat = (accPtr p xs j).toNat+40 :=
    u64_add_ofNat_toNat_noWrap (k := 40) (by omega)
  have big := stride h idx dst
  rw [(BankSpan.bounds h.wire (BankTable.member idx) dst).data] at big
  have ord := order h (i := 1) (Nat.le_of_lt later) (Nat.le_of_lt idx)
  refine ⟨stack,?_,?_⟩
  · intro k first final
    exact keep k (by omega) (by unfold Outside inSpanNat;constructor <;> omega)
  · have id := (BankLayout.instruction h.wire h.low).2.2
    have input := (BankLayout.instruction h.wire h.low).2.1.fits
    rw [BankWire.message,BankWire.length] at input
    have ip : (OwnerPair.program p xs len).toNat =
        (OwnerPair.message p xs).toNat+len.toNat := by
      have nowrap := h.wire.noWrap
      have bound := id.bytes.fits
      have top : (afterAccsPtr p xs).toNat = p.toNat+8+totalAccsBytes xs :=
        h.wire.accPtr_toNat (Nat.le_refl _)
      have msg : (OwnerPair.message p xs).toNat = (afterAccsPtr p xs).toNat+8 :=
        u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
      exact u64_add_toNat_noWrap (by omega)
    refine ⟨Nat.le_trans stack id.above,id.bytes.fits,?_⟩
    intro l hl
    have limit := id.bytes.fits
    have atPtr : (OwnerPair.program p xs len+UInt64.ofNat l).toNat =
        (OwnerPair.program p xs len).toNat+l := u64_add_ofNat_toNat_noWrap (by omega)
    rw [keep _ (by omega) (by unfold Outside inSpanNat;constructor <;> omega),id.bytes.data]

theorem afterSave (idx : j < xs.length) (later : 1 < j)
    (payer : (descriptor xs 0).isDup = false) (dst : (descriptor xs j).isDup = false)
    (call : Call s w (accPtr p xs 0) (accPtr p xs j) 124) {a : Key}
    (write : StoreImage.Updated w t (AccountView.dataPtr (accPtr p xs j)) (RegisterExec.base a b))
    (level : t.stackSp = w.stackSp) : Window s t p xs len j := by
  refine afterCall h idx later payer dst (n := 124) (by decide) (by rw [level];exact call.stack) ?_
  intro k high out
  have off := (BankSpan.bounds h.wire (BankTable.member idx) dst).data
  have cap := (BankLayout.slot h.wire (BankTable.member idx) dst).2.2.2.2
  have owner : (AccountView.ownerPtr (accPtr p xs j)).toNat = (accPtr p xs j).toNat+40 :=
    u64_add_ofNat_toNat_noWrap (k := 40) (by omega)
  have no := out.2
  have len : (RegisterExec.base a b).length = 124 := by
    simp [RegisterExec.base,RegisterExec.prefixBytes,Creation.zeros,asBytes,Wire.width]
  refine (write.frame k ?_).trans (call.keep k high out)
  unfold inSpanNat at no ⊢
  rw [show (124:Ptr).toNat = 124 by rfl] at no
  omega

end Program.BankRegWindow
