import LaneEndDebit

namespace Program.LaneEndPaid
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire LaneEndCredit
variable {s t : SvmState} {m l amount : Ptr} {ma cash : Raw}

open LaneEndLedger LaneEndDebit LaneEndSigns

theorem stored (h : Layout s m l ma cash) {y : Ledger}
    (positive : 0 < amount.toNat) (ok : pay (ledger cash) amount.toNat = some y) :
    StoreImage.Updated s (staged s l cash amount) l (record cash y).data ∧
    (record cash y).data.length = 76 := by
  have x := written h.balances h.size (word cash 44+amount)
    (word cash 60-amount) (word cash 68+1)
  have len := h.size
  obtain ⟨_,_,active,pool,seq⟩ := conserved ok
  obtain ⟨bound,_,room⟩ := bounded ok positive
  rw [ite_eq_right (Nat.ne_of_gt positive)] at seq
  change y.active = read cash.data 44 8 + amount.toNat at active
  change y.settlement + amount.toNat = read cash.data 60 8 at pool
  change y.sequence = read cash.data 68 8 + 1 at seq
  have left : (word cash 44+amount).toNat = y.active := by
    rw [UInt64.toNat_add,wordNat,← active,Nat.mod_eq_of_lt (by unfold limit at bound;omega)]
  have right : (word cash 60-amount).toNat = y.settlement := by
    rw [UInt64.toNat_sub_of_le,wordNat]
    · omega
    · rw [UInt64.le_iff_toNat_le,wordNat];omega
  have next : (word cash 68+1).toNat = y.sequence := by
    rw [UInt64.toNat_add,wordNat,show (1:UInt64).toNat=1 by rfl,← seq,Nat.mod_eq_of_lt room]
  have first := length64 cash.data 44 (word cash 44+amount) (by omega)
  have second := length64 (write64 cash.data 44 (word cash 44+amount)) 60 (word cash 60-amount) (by omega)
  have third := length64 (write64 (write64 cash.data 44 (word cash 44+amount)) 60
    (word cash 60-amount)) 68 (word cash 68+1) (by omega)
  have out := third.trans (second.trans (first.trans len))
  simp only [write64,left,right,next] at x out
  exact ⟨x,out⟩

structure Effect (s t : SvmState) (m l : Ptr) (ma cash : Raw) (n : Nat) (y : Ledger) : Prop where
  margin : BytesAt t m (set ma 83 8 (read ma.data 83 8+n)).data
  balances : BytesAt t l (record cash y).data
  outside : ∀ j, ¬ inSpanNat m 1698 j → ¬ inSpanNat l 76 j → t.mem j = s.mem j
  quiet : traceOf t = traceOf s

theorem both (h : Layout s m l ma cash) {y : Ledger}
    (positive : 0 < amount.toNat) (ok : pay (ledger cash) amount.toNat = some y)
    (bound : read ma.data 83 8 + amount.toNat ≤ limit) :
    Effect s (result s m l ma cash amount) m l ma cash amount.toNat y := by
  obtain ⟨out,len⟩ := stored h positive ok
  have z := h.acctSize
  have mid : BytesAt (staged s l cash amount) m ma.data :=
    CreateStore.preserved out h.account (by rw [len,z];exact h.apart.symm)
  have write := StoreImage.word mid 83 (word ma 83+amount) (by omega)
  have size := (length64 ma.data 83 (word ma 83+amount) (by omega)).trans z
  have after := CreateStore.preserved write out.data (by rw [size,len];exact h.apart)
  have val : (word ma 83+amount).toNat = read ma.data 83 8+amount.toNat := by
    rw [UInt64.toNat_add,wordNat,Nat.mod_eq_of_lt (by unfold limit at bound;omega)]
  refine ⟨?_,after,?_,write.quiet.trans out.quiet⟩
  · have image := write.data
    rw [write64,val] at image
    exact image
  · intro j a b
    exact (write.frame j (by rw [size];exact a)).trans (out.frame j (by rw [len];exact b))

end Program.LaneEndPaid
