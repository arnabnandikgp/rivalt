import CancelDistinctRelease

namespace Program.CancelDistinctWire
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame)
variable {s t w bank : SvmState} {p len : Ptr}
variable {xs : List SerializedAccSpec} {m : Nat}
open BankTable (descriptor)
variable {i : Ptr}
open AccountView (dataPtr)
open CancelPriorInput (Input)
open PlacementContext (base)
open CancelPriorStart (before)
open GovernInput (after)
variable {bs : Bytes}
variable {idx j : Nat}
open BankFundSpace (monotone)

/- A write to one original slot leaves even the duplicate markers in
the serialized bank readable. It requires no table of unique keys. -/
variable (h : BankObserved.Input s p xs len) (fr : Frame s w m)
    (index : idx < xs.length) (orig : (descriptor xs idx).isDup = false)
    (write : StoreImage.Updated w t (dataPtr (accPtr p xs idx)) bs)
    (width : bs.length = (descriptor xs idx).dataLen.toNat)
include h fr index orig write width

theorem header (lt : j < xs.length) : ValidAccSlot t (accPtr p xs j) xs[j] := by
  have written := BankSpan.bounds h.wire (BankTable.member index) orig
  have lo := h.low
  have base := h.wire.aboveAccLo
  have addr := h.wire.accPtr_toNat (Nat.le_of_lt lt)
  have stay (x : Ptr) (ge : (accPtr p xs j).toNat ≤ x.toNat)
      (hi : x.toNat < (accPtr p xs j).toNat+88) : t.mem x = s.mem x := by
    apply Eq.trans (write.frame x ?_) (fr.keep x (by omega))
    unfold inSpanNat
    rw [width]
    have start := written.data
    have stop := written.limit
    by_cases early : j ≤ idx
    · have le := monotone h early (Nat.le_of_lt index)
      omega
    · have le := monotone h (i:=idx+1) (j:=j) (by omega) (Nat.le_of_lt lt)
      omega
  have valid := h.wire.slotsValid j lt
  by_cases original : xs[j].isDup = false
  · obtain ⟨_,_,_,_,fit⟩ := BankLayout.slot h.wire (List.getElem?_eq_getElem lt) original
    exact BankFrame.header valid original stay (by omega)
  · have dup : xs[j].isDup = true := by simpa using original
    rw [ValidAccSlot,ite_eq_left dup] at valid ⊢
    exact ⟨Eq.trans (stay _ (by omega) (by omega)) valid.1,valid.2⟩

theorem serialized : ValidSerializedInput t p xs len := by
  have written := BankSpan.bounds h.wire (BankTable.member index) orig
  have lo := h.low
  have base := h.wire.aboveAccLo
  have endAt := h.wire.noWrap
  have before := h.wire.accPtr_toNat (Nat.le_of_lt index)
  have after : (afterAccsPtr p xs).toNat = p.toNat+8+totalAccsBytes xs :=
    h.wire.accPtr_toNat (Nat.le_refl _)
  have extent : (accPtr p xs (idx+1)).toNat ≤ (afterAccsPtr p xs).toNat :=
    monotone h index (Nat.le_refl _)
  have stop := written.limit
  have start := written.data
  refine ⟨base,endAt,h.wire.lenLt64,?_,fun _ lt => header h fr index orig write width lt,?_⟩
  · refine Eq.trans (MemBytes.readU64_of_mem_eq (by omega) ?_) h.wire.numAccsEq
    intro j ge lt
    exact (write.frame j (by unfold inSpanNat;rw [width];omega)).trans (fr.keep j (by omega))
  · refine Eq.trans (MemBytes.readU64_of_mem_eq (by omega) ?_) h.wire.ixLenEq
    intro j ge lt
    exact (write.frame j (by unfold inSpanNat;rw [width];omega)).trans (fr.keep j (by omega))

end Program.CancelDistinctWire
