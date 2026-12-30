import TickRound

namespace Program.TickDivide
open LeanSVM LeanSVM.Verify Venue WideMemory WideOperation WideStep

/-! Process all sixteen bytes of the absolute tick numerator. The
denominator bound is a check in the program. The 72-bit input limit
for funding division does not apply to tick placement. -/
def guardD (d : Ptr) : SolanaM Unit := do
  Owner.check (!(← Wide.zero d) && (← loadU64 d 8) < 0x4000000000000000)

def body (q r a x d : Ptr) (negative : Bool) : SolanaM Unit := do
  WideDivide.init q r
  guardD d
  WideScan.scan q r a x d 16
  TickRound.finish q r a negative

theorem parts (q x d : Ptr) (negative : Bool) :
    Tick.quotient q x d negative = (do
      let r ← stackAlloc 32
      Wide.set (r+16) 1 0
      body q r (r+16) x d negative) := by
  simp only [body,guardD,WideDivide.init,WideScan.scan,TickRound.finish,GovernRole.assoc,
    CreateInvoke.pureBind]
  rfl

theorem guard (s t : SvmState) (d : Ptr) :
    guardD d s = .ok () t ↔ (0 < value s d ∧ value s d < 2^126) ∧ t = s := by
  simp only [guardD,bind_ok_iff,Owner.check,require_ok_iff,
    WideOperation.zero,SvmStep.ok.injEq,loadU64,rawLoadU64]
  have hi := (WideDivide.high s d d).1
  simp
  grind

variable {s : SvmState} {q r a x d : Ptr}

theorem run (h : WideScan.Layout q r a x d) (one : value s a = 1)
    (ok : 0 < value s d ∧ value s d < 2^126) (negative : Bool) :
    ∃ t, body q r a x d negative s = .ok () t ∧ Frame s t q r ∧
      value t q = WideDivide.pack ((if negative then -(value s x : Int) else value s x) / value s d) ∧
      value t r = value s x % value s d := by
  have initLayout : WideScan.Layout q r a a d := ⟨h.toLayout,h.fa,h.qa,h.ra⟩
  have initOK : WideDivide.Allowed s a a d := by unfold WideDivide.Allowed; omega
  obtain ⟨u,setup,f,pre⟩ := WideDivide.start initLayout initOK
  have pass := (guard u u d).mpr ⟨by rw [f.other h.fd h.qd h.rd];exact ok,rfl⟩
  obtain ⟨v,scan,g,quo,rem⟩ := WideScan.result h 16 (by decide) (show value u x < 256^16 from size u x) pre
  rw [f.other h.fa h.qa h.ra,f.other h.fb h.qb h.rb,f.other h.fd h.qd h.rd,one,Nat.mul_one] at quo rem
  have first := f.thenFrame g
  obtain ⟨t,finish,out⟩ := TickRound.run (r := r) h.fq ((first.other h.fa h.qa h.ra).trans one) negative
  rw [quo,rem,TickRound.exactFloor _ _ _ (size s x) ok.1] at out
  refine ⟨t,?_,?_,out.eq,(out.other h.fr h.qr).trans rem⟩
  · rw [body]
    exact (bind_ok_iff ..).mpr ⟨(),_,setup,(bind_ok_iff ..).mpr ⟨(),_,pass,
      (bind_ok_iff ..).mpr ⟨(),_,scan,finish⟩⟩⟩
  · exact ⟨fun p i j => (out.keep p i).trans (first.keep p i j),out.level.trans first.level,
      out.quiet.trans first.quiet⟩

end Program.TickDivide
