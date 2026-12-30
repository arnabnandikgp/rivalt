import ActivateOrdinary

namespace Program.ActivateWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents StoreImage

def state (st : Raw) (next : UInt64) :=
  {st with data := Wire.put st.data 42 (encode 8 next.toNat ++ [2])}
def risk (a : Raw) (next seq : UInt64) :=
  {a with data := write64 (write64 a.data 169 next) 230 seq}

theorem update {s : SvmState} {sp ap : Ptr} {st a : Raw}
    (status : BytesAt s sp st.data) (snap : BytesAt s ap a.data)
    (ss : st.data.length = 51) (sz : a.data.length = 243)
    (sep : sp.toNat+51 ≤ ap.toNat) (rev seq : UInt64) :
    OwnerDual.Both s ((ActivateProof.started s sp ap rev).writeU64 (ap+230) seq) sp ap
      (state st (rev+1)).data (risk a (rev+1) seq).data := by
  have b := OwnerDual.start status snap (by rw [ss];exact sep)
  have step := StoreImage.word b.left 42 (rev+1) (by omega)
  have size := length64 st.data 42 (rev+1) (by omega)
  have b1 := OwnerDual.leftStep b step size
  have tag := StoreImage.byte b1.left 50 2 (by omega)
  have len := (overwrite (write64 st.data 42 (rev+1)) [2] 50 (by simp [size,ss])).1
  have b2 := OwnerDual.leftStep b1 tag len
  have lock := StoreImage.word b2.right 169 (rev+1) (by omega)
  have keep := length64 a.data 169 (rev+1) (by omega)
  have b3 := OwnerDual.rightStep b2 lock keep
  have last := StoreImage.word b3.right 230 seq (by omega)
  have done := OwnerDual.rightStep b3 last (length64 _ 230 seq (by omega))
  rw [write64,ObserveProject.adjacent _ _ _ _ _ (by rw [width]) (by omega)] at done
  exact done

structure Context (s : SvmState) (sp ap : Ptr) (st a : Raw) (c : RiskWire.Clock) : Prop where
  ordinary : ActivateOrdinary.Context s ap a c
  status : BytesAt s sp st.data
  size : st.data.length = 51
  above : s.stackSp.toNat ≤ sp.toNat
  sep : sp.toNat+51 ≤ ap.toNat

structure Effect (s t : SvmState) (sp ap : Ptr) (x y : Raw) : Prop where
  state : BytesAt t sp x.data
  risk : BytesAt t ap y.data
  frame : ∀ q : Ptr, s.stackSp.toNat ≤ q.toNat →
    ¬inSpanNat sp 51 q → ¬inSpanNat ap 243 q → t.mem q = s.mem q
  quiet : traceOf t = traceOf s

variable {s t : SvmState} {sp ap : Ptr} {st a : Raw} {c : RiskWire.Clock}

theorem effect (h : Context s sp ap st a c) (rev seq : UInt64) :
    Effect s ((ActivateProof.started (ActivateOrdinary.result s) sp ap rev).writeU64 (ap+230) seq)
      sp ap (state st (rev+1)) (risk a (rev+1) seq) := by
  have frame := (ActivateOrdinary.clock h.ordinary).2.2
  have im := OwnerScratch.keepInput h.status h.above (GovernInput.below frame)
  have snap := OwnerScratch.keepInput h.ordinary.snap h.ordinary.above (GovernInput.below frame)
  have out := update im snap h.size h.ordinary.size h.sep rev seq
  have l : (state st (rev+1)).data.length = 51 :=
    (overwrite st.data (encode 8 (rev+1).toNat ++ [2]) 42 (by simp [width,h.size])).1.trans h.size
  have r : (risk a (rev+1) seq).data.length = 243 := by
    have full := (length64 a.data 169 (rev+1) (by rw [h.ordinary.size];decide)).trans h.ordinary.size
    exact (length64 _ 230 seq (by rw [full];decide)).trans full
  refine ⟨out.left,out.right,?_,out.quiet.trans frame.trace⟩
  intro q hi no1 no2
  rw [out.frame q (by rw [l];exact no1) (by rw [r];exact no2),frame.keep q hi]

end Program.ActivateWrite
