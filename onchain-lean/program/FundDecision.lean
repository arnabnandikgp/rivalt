import FundGrace

namespace Program.FundDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement

def price (f : Raw) := (int f (offset f) 16).toNat

def branch (k e period cap stop now reason : Ptr) : SolanaM Unit := do
  if reason == 0 then
    Fund.increment k e period cap
  else
    FundGrace.wait (e+160) stop now period

structure Input (s : SvmState) (k e cap stop now : Ptr) (f : Raw) (y : Int × Nat) : Prop where
  room : 80 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ e.toNat
  size : e.toNat+208 ≤ 2^64
  capWord : cap.toNat = (config f).cap
  valid : FundConfig.Valid f
  coverage : (s.readU32 (e+124)).toNat = y.2
  mark : FundSigned.signed (value s k) = int f (offset f) 16
  mag : FundSigned.signed (value s (e+128)) = y.1
  span : y.2 ≤ (config f).seconds
  integral : y.1.natAbs ≤ 10^21*y.2
  close : stop.toNat < 2^63
  time : now.toNat < 2^63

def Allowed (f : Raw) (stop now n : Nat) :=
  permitted (config f) now stop n (validMark f stop) ∧
    (why (config f) n (validMark f stop) ≠ 0 ∨ price f ≤ limit)

def due (f : Raw) (stop : Nat) (y : Int × Nat) :=
  amount (config f) (price f) y.1 y.2 (validMark f stop)

variable {s : SvmState} {k e cap stop now : Ptr} {f : Raw} {y : Int × Nat}
    (h : Input s k e cap stop now f y)

include h in
theorem paid (yes : why (config f) y.2 (validMark f stop.toNat) = 0) :
    Spec s (Fund.increment k e (FundContext.period f) cap)
      (price f ≤ limit) (fun t => FundGrace.Output s t (e+160) (due f stop.toNat y)) := by
  obtain ⟨cover,mark⟩ := (covered ..).mp yes
  have pos : 0 < price f := by
    simp only [validMark,Bool.and_eq_true,decide_eq_true_eq] at mark
    unfold price
    omega
  have profile := (FundContext.profile f).2
  let z : FundClip.Terms := ⟨config f,y.2,price f,y.1⟩
  have args : FundIncrement.Input s k e (FundContext.period f) cap z :=
    ⟨h.room,h.below,h.size,(FundContext.profile f).1,h.capWord,h.coverage,
      congrArg Int.toNat h.mark,h.mag,by change (config f).seconds ≤ _;omega,
      by change 0 < y.2;omega,h.span,h.integral⟩
  have cond : price f ≤ limit ↔ FundIncrement.Allowed z :=
    ⟨fun le => ⟨pos,le,h.valid⟩,fun ok => ok.2.1⟩
  apply (FundIncrement.run args).map cond
  intro t _ out
  have space := h.room
  have sp : (FundIncrement.scratch s).toNat+80 = s.stackSp.toNat := by
    rw [FundIncrement.scratch,u64_sub_toNat_noWrap (by change 80 ≤ _;omega),
      show (80:Ptr).toNat = 80 by rfl];omega
  rw [due,amount,ite_eq_left yes]
  refine ⟨out.quo,out.rem,out.den,?_,?_,out.quiet⟩
  · intro j hi no
    exact out.keep j (by omega) no
  · rw [out.level]
    change (FundIncrement.scratch s).toNat ≤ _
    omega

include h in
theorem run :
    Spec s (branch k e (FundContext.period f) cap stop now (why (config f) y.2 (validMark f stop.toNat)))
      (Allowed f stop.toNat now.toNat y.2)
      (fun t => FundGrace.Output s t (e+160) (due f stop.toNat y)) := by
  by_cases yes : why (config f) y.2 (validMark f stop.toNat) = 0
  · simp only [branch,beq_iff_eq,yes,ite_true,Allowed,permitted,true_or,ne_eq,not_true_eq_false,
      false_or,true_and]
    exact paid h yes
  · have size := h.size
    have pos : (e+160).toNat = e.toNat+160 := u64_add_ofNat_toNat_noWrap (k := 160) (by omega)
    simp only [branch,beq_iff_eq,Allowed,permitted,due,amount,ne_eq,yes,ite_false,false_or,
      not_false_eq_true,true_or,and_true]
    exact FundGrace.run s f (e+160) stop now (by omega) h.close h.time

end Program.FundDecision
