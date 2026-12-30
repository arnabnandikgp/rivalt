import FundClip

namespace Program.FundScale
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundClip FundScratch

/-! Compute the comparison in five scratch words, below the live
event. Prove that each multiplication fits before erasing its modulus. -/
def scale (p src covered cap : Ptr) : SolanaM Unit := do
  Wide.abs p src
  Wide.scale (p+16)
  Wide.times (p+16) (p+16) (8*covered)
  Wide.times (p+32) (p+16) cap
  Wide.times (p+48) p 10000

structure Scaled (s t : SvmState) (p : Ptr) (z : Terms) : Prop where
  mag : value t p = z.integral.natAbs
  hour : value t (p+16) = hourly z
  cap : value t (p+32) = bound z
  cmp : value t (p+48) = scaled z
  tail : Tail s t (p.toNat+80)

variable {s t : SvmState} {p q src covered cap : Ptr} {z : Terms}

theorem times (s : SvmState) {op x factor : Ptr} {a b : Nat} (fit : Fits op)
    (left : value s x = a) (right : factor.toNat = b) (size : a*b < 2^128) :
    WideOperation.Writes s (Wide.times op x factor) op (a*b) := by
  have h := WideOperation.times s fit x factor
  rw [left,right,Nat.mod_eq_of_lt size] at h
  exact h

theorem run (l : Layout p q) (h : Valid z) (input : FundSigned.signed (value s src) = z.integral)
    (c : covered.toNat = z.covered) (a : cap.toNat = z.cfg.cap) :
    ∃ t, scale p src covered cap s = .ok () t ∧ Scaled s t p z := by
  have r := l.apart
  have dur := h.duration
  have hi := h.period
  have mul : (8*covered).toNat = 8*z.covered := by
    rw [UInt64.toNat_mul,c,show (8:Ptr).toNat = 8 by rfl,Nat.mod_eq_of_lt (by omega)]
  obtain ⟨_,hour,lim,cmp⟩ := limits h
  obtain ⟨u,op,abs⟩ := FundSigned.absolute s (l.fit 0) src
  rw [input] at abs
  obtain ⟨v,set,unit⟩ := FundRate.scale u (l.fit 1)
  obtain ⟨w,op2,period⟩ := times v (l.fit 1) unit.eq mul hour
  obtain ⟨j,op3,max⟩ := times w (l.fit 2) period.eq a lim
  have mag : value j p = z.integral.natAbs :=
    (max.other (l.fit 0) (l.sep 2 0)).trans
      ((period.other (l.fit 0) (l.sep 1 0)).trans ((unit.other (l.fit 0) (l.sep 1 0)).trans abs.eq))
  obtain ⟨t,op4,out⟩ := times j (l.fit 3) mag (show (10000:Ptr).toNat = 10000 by rfl) cmp
  have low (i : Nat) (small : i < 5) : (cell p q i).toNat+16 ≤ p.toNat+80 := by
    rw [l.pos i (by omega),ite_eq_left (by omega)];omega
  have live := (stored abs (low 0 (by decide))).thenTail
    ((stored (unit.append period) (low 1 (by decide))).thenTail
      ((stored max (low 2 (by decide))).thenTail (stored out (low 3 (by decide)))))
  refine ⟨t,?_,(out.other (l.fit 0) (l.sep 3 0)).trans mag,
    (out.other (l.fit 1) (l.sep 3 1)).trans ((max.other (l.fit 1) (l.sep 2 1)).trans period.eq),
    (out.other (l.fit 2) (l.sep 3 2)).trans max.eq,out.eq,live⟩
  exact (bind_ok_iff ..).mpr ⟨(),_,op,(bind_ok_iff ..).mpr ⟨(),_,set,
    (bind_ok_iff ..).mpr ⟨(),_,op2,(bind_ok_iff ..).mpr ⟨(),_,op3,op4⟩⟩⟩⟩

end Program.FundScale
