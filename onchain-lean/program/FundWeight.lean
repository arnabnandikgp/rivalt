import FundIntegral

namespace Program.FundWeight
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundSpec FundInterval FundIntegral FundScratch

def scratch (s : SvmState) := s.stackSp-32
def alloc (s : SvmState) := {s with stackSp := scratch s}

structure Place (s : SvmState) (x out : Ptr) : Prop where
  room : 32 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ out.toNat
  above : out.toNat+20 ≤ x.toNat

structure Live (s t : SvmState) : Prop where
  keep : ∀ p : Ptr, s.stackSp.toNat ≤ p.toNat → t.mem p = s.mem p
  level : t.stackSp = scratch s
  quiet : traceOf t = traceOf s

variable {s t u : SvmState} {x out : Ptr} {a : Acc} {c : Schedule} {now : Int}

theorem Place.pos (l : Place s x out) : (scratch s).toNat+32 = s.stackSp.toNat := by
  have lo := l.room
  rw [scratch,UInt64.toNat_sub_of_le s.stackSp 32 (UInt64.le_iff_toNat_le.mpr lo),
    show (32:UInt64).toNat = 32 by rfl]
  omega

theorem Place.fit (l : Place s x out) : Fits (scratch s) :=
  Nat.le_trans (by have := l.pos;omega) (Nat.le_of_lt s.stackSp.toNat_lt)

theorem Place.endPos (l : Place s x out) : (scratch s+16).toNat = (scratch s).toNat+16 :=
  u64_add_ofNat_toNat_noWrap (k := 16) (by have := l.pos;have := s.stackSp.toNat_lt;omega)

theorem Place.other (l : Place s x out) : Fits (scratch s+16) := by
  unfold Fits
  rw [l.endPos]
  have := l.pos
  have := s.stackSp.toNat_lt
  omega

theorem Place.result (l : Place s x out) : out.toNat+20 ≤ 2^64 :=
  Nat.le_trans l.above (Nat.le_of_lt x.toNat_lt)

theorem Live.thenTail (f : Live s t) (g : Tail t u s.stackSp.toNat) : Live s u :=
  ⟨fun y i => (g.keep y i).trans (f.keep y i),g.level.trans f.level,g.quiet.trans f.quiet⟩

theorem Live.previous (f : Live s t) (l : Place s x out) (a0 : Previous s x a) :
    value t (x+66) = WideDivide.pack a.rate ∧ value t (x+82) = WideDivide.pack a.integral := by
  have room := a0.room
  have lo := l.below
  have hi := l.above
  have same (i : Nat) (h : i ≤ 134) :
      value t (x+UInt64.ofNat i) = value s (x+UInt64.ofNat i) := by
    have := u64_add_ofNat_toNat_noWrap (a := x) (k := i) (by omega)
    exact unchanged (by unfold Fits;omega) (fun y j _ => f.keep _ (by omega))
  exact ⟨(same 66 (by decide)).trans a0.rateWord,(same 82 (by decide)).trans a0.integralWord⟩

def applyRate (p x out covered duration : Ptr) : SolanaM Unit := do
  Wide.times p (x+66) duration
  Wide.add out p (x+82)
  storeU32 out 16 (covered+duration).toUInt32

theorem run (l : Place s x out) (a0 : Previous s x a) (f : Live s t)
    (covered duration : Ptr) (elapsed : duration.toNat = dt c now a)
    (count : (covered+duration).toUInt32.toNat = a.covered+dt c now a) :
    ∃ u, applyRate (scratch s) x out covered duration t = .ok () u ∧
      Result s u out (a.integral + a.rate * dt c now a,a.covered + dt c now a) := by
  obtain ⟨v,scale,r⟩ := WideOperation.times t l.fit (x+66) duration
  rw [(f.previous l a0).1,elapsed,FundSigned.product] at r
  have pos := l.pos
  have g := f.thenTail (stored r (by omega))
  have fit := l.result
  obtain ⟨w,add,m⟩ := WideOperation.add v (p := out) (by unfold Fits;omega) (scratch s) (x+82)
  rw [r.eq,(g.previous l a0).2,Nat.add_comm,FundSigned.sum] at m
  obtain ⟨u,op,z⟩ := FundIntegral.write
    (y := (a.integral + a.rate * dt c now a,a.covered + dt c now a)) m fit _ count
  have sp : u.stackSp = v.stackSp := by
    have e : u = w.writeU32 (out+16) (covered+duration).toUInt32 := by
      change SvmStep.ok () (w.writeU32 (out+16) (covered+duration).toUInt32) = .ok () u at op
      cases op;rfl
    rw [e];exact m.level
  refine ⟨u,(bind_ok_iff ..).mpr ⟨(),_,scale,(bind_ok_iff ..).mpr ⟨(),_,add,op⟩⟩,
    z.integral,z.covered,?_,.inr (sp.trans g.level),z.quiet.trans g.quiet⟩
  intro p above no
  exact (z.keep p (by rw [g.level];omega) no).trans (g.keep p above)

end Program.FundWeight
