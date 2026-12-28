import WideRemainder

namespace Program.WideStep
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory WideOperation WideRemainder

/-! One source step for a bit of the multiplier. The invariant records
the quotient and remainder of the complete prefix and the memory
outside the two output cells. -/

def shift (q digit : Ptr) : SolanaM Unit := do
  let old ← loadU64 q 0
  let low := (old <<< 1) + digit
  let carry : UInt64 := if low < digit then 1 else 0
  Wide.set q low (((← loadU64 q 8) <<< 1) + (old >>> 63) + carry)

theorem shifted (s : SvmState) {q : Ptr} (fq : Fits q) (k : UInt64) :
    Writes s (shift q k) q ((2*value s q+k.toNat) % 2^128) := by
  let lo := s.readU64 q
  let hi := s.readU64 (q+8)
  let low := (lo <<< 1) + k
  obtain ⟨t,op,out⟩ := WideOperation.set s fq low
    (((hi <<< 1)+(lo >>> 63))+(if low < k then 1 else 0))
  have h := WideValue.shift lo hi k
  dsimp only at h
  unfold low at out
  rw [h] at out
  refine ⟨t,?_,out⟩
  simp only [shift,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero]
  exact op

theorem branch {α β : Type} {p : Prop} [Decidable p] (x y : SolanaM α) (f : α → SolanaM β) :
    ((if p then x else y) >>= f) = (if p then x >>= f else y >>= f) := by
  split <;> rfl

theorem parts (q r a d bit : Ptr) :
    Wide.step q r a d bit = (do
      extend r a bit
      let k ← correct r d
      shift q k) := by
  simp only [extend,correct,shift,GovernRole.assoc,CreateInvoke.pureBind,branch]
  rfl

structure Layout (q r a d : Ptr) : Prop where
  fq : Fits q
  fr : Fits r
  fa : Fits a
  fd : Fits d
  qr : Apart q r
  qa : Apart q a
  qd : Apart q d
  ra : Apart r a
  rd : Apart r d

structure Frame (s t : SvmState) (q r : Ptr) : Prop where
  keep : ∀ p, Outside q p → Outside r p → t.mem p = s.mem p
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

variable {s t u : SvmState} {q r a d p : Ptr}

theorem Frame.thenFrame (first : Frame s t q r) (last : Frame t u q r) : Frame s u q r :=
  ⟨fun x i j => (last.keep x i j).trans (first.keep x i j),last.level.trans first.level,
    last.quiet.trans first.quiet⟩

theorem Frame.other (f : Frame s t q r) (fit : Fits p) (qa : Apart q p) (ra : Apart r p) :
    value t p = value s p := by
  apply unchanged fit
  intro x lo hi
  unfold Apart at qa ra
  exact f.keep _ (by unfold Outside inSpanNat;omega) (by unfold Outside inSpanNat;omega)

def Prefix (s : SvmState) (q r a d : Ptr) (n : Nat) :=
  value s q * value s d + value s r = n * value s a ∧ value s r < value s d ∧
    value s a ≤ value s d ∧ value s d < 2^126

theorem advance (h : Layout q r a d) (bit : Ptr) {n : Nat} (pre : Prefix s q r a d n)
    (room : 2*n+bval bit < 2^72) :
    ∃ t, Wide.step q r a d bit s = .ok () t ∧ Frame s t q r ∧ Prefix t q r a d (2*n+bval bit) := by
  obtain ⟨eq,small,num,den⟩ := pre
  have single : bval bit ≤ 1 := by unfold bval;split <;> decide
  obtain ⟨ok,fit,lo,rel⟩ := WideProof.stepBounds _ _ _ _ _ _ eq small num single room den
  obtain ⟨v,op,ext⟩ := extended h.fr h.fa h.ra bit ok
  obtain ⟨w,last,rem⟩ := corrected v h.fr h.fd h.rd
  rw [ext.eq,ext.other h.fd h.rd] at last rem
  let k := WideProof.digit (2*value s r+bval bit*value s a) (value s d)
  have rOut := ext.append rem
  have same := rOut.other h.fq (Or.symm h.qr)
  obtain ⟨post,done,qOut⟩ := shifted w h.fq (UInt64.ofNat k)
  have kfit : k < 2^64 := by
    have kmax := (WideProof.correction _ _ _ _ small num single).2.1
    change k ≤ 2 at kmax
    omega
  have bound : 2*value s q+k < 2^128 := Nat.lt_trans fit (by decide)
  rw [same,UInt64.toNat_ofNat',Nat.mod_eq_of_lt kfit,Nat.mod_eq_of_lt bound] at qOut
  have frame : Frame s post q r :=
    ⟨fun x i j => (qOut.keep x i).trans (rOut.keep x j),qOut.level.trans rOut.level,
      qOut.quiet.trans rOut.quiet⟩
  refine ⟨post,?_,frame,?_⟩
  · rw [parts]
    exact (bind_ok_iff ..).mpr ⟨(),_,op,(bind_ok_iff ..).mpr ⟨_,_,last,done⟩⟩
  · rw [Prefix,qOut.eq,qOut.other h.fr h.qr,rOut.eq,frame.other h.fa h.qa h.ra,frame.other h.fd h.qd h.rd]
    exact ⟨rel,lo,num,den⟩

end Program.WideStep
