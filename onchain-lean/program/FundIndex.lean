import FundReset

namespace Program.FundIndex
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk

def update (p e : Ptr) : SolanaM Unit := do
  Wide.copy (e+144) (p+181)
  Wide.add (e+208) (e+144) (e+160)
  SolanaM.require (← Fund.bounded (e+208)) 6032

structure Effect (s t : SvmState) (e : Ptr) (a f : Raw) (y : Int × Nat) : Prop where
  before : BytesAt t (e+144) (field a 181 16)
  after : BytesAt t (e+208) (enc 16 (index a f y))
  keep : ∀ j : Ptr, Outside (e+144) j → Outside (e+208) j → t.mem j = s.mem j
  quiet : traceOf t = traceOf s
  level : t.stackSp = s.stackSp

theorem bound {c : RiskWire.Clock} {a f x : Raw} {y : Int × Nat}
    (ready : FundContext.Ready a f x) (ok : DecisionOk c a f x y) (cfg : FundConfig.Valid f) :
    (index a f y).natAbs < 2^127 := by
  have first := ready.2.2
  have second := (bounds ok cfg).1
  simp only [Portfolio.within,scale,Bool.and_eq_true,decide_eq_true_eq] at first
  unfold index
  omega

theorem check (s : SvmState) (p : Ptr) (n : Int) (word : value s p = WideDivide.pack n)
    (size : n.natAbs < 2^127) :
    Fund.bounded p s = .ok (Portfolio.within n scale) s := by
  rw [FundSigned.bounded,word,FundSigned.representable _ size]
  have eq : decide (n.natAbs ≤ 10^21) = Portfolio.within n scale := by
    apply Bool.eq_iff_iff.mpr
    simp only [Portfolio.within,scale,Bool.and_eq_true,decide_eq_true_eq]
    omega
  rw [eq]

variable {s : SvmState} {p e : Ptr} {a f x : Raw} {y : Int × Nat} {c : RiskWire.Clock}

theorem run (im : BytesAt s p a.data) (len : a.data.length = 243)
    (ready : FundContext.Ready a f x) (ok : DecisionOk c a f x y) (cfg : FundConfig.Valid f)
    (room : e.toNat+240 ≤ p.toNat) (ticks : value s (e+160) = WideDivide.pack (delta a f y).ticks) :
    Spec s (update p e) (Portfolio.within (index a f y) scale = true)
      (fun t => Effect s t e a f y) := by
  have top := p.toNat_lt
  have pos0 : (e+144).toNat = e.toNat+144 := u64_add_ofNat_toNat_noWrap (k := 144) (by omega)
  have pos1 : (e+160).toNat = e.toNat+160 := u64_add_ofNat_toNat_noWrap (k := 160) (by omega)
  have pos2 : (e+208).toNat = e.toNat+208 := u64_add_ofNat_toNat_noWrap (k := 208) (by omega)
  have first : Fits (e+144) := by unfold Fits;omega
  have last : Fits (e+208) := by unfold Fits;omega
  obtain ⟨u,op,old⟩ := WideOperation.copy s first (p+181)
  obtain ⟨t,step,out⟩ := WideOperation.add u last (e+144) (e+160)
  have seen : value u (e+160) = WideDivide.pack (delta a f y).ticks :=
    (old.other (by unfold Fits;omega) (by unfold Apart;omega)).trans ticks
  have prev : value s (p+181) = WideDivide.pack (int a 181 16) := by
    have prev : FundSigned.signed (value s (p+181)) = int a 181 16 := FundSigned.decode im 181 (by omega)
    rw [← prev,FundSigned.valid _ (WideMemory.size ..)]
  rw [old.eq,prev,seen,FundSigned.sum] at out
  have sum : value t (e+208) = WideDivide.pack (index a f y) := out.eq
  have data := WideMemory.bytes t (e+208) last
  rw [sum] at data
  obtain ⟨src,n⟩ := RegisterWrite.slice im 181 16 (by omega) (by decide)
  have pre := wide old first
  change BytesAt s (p+181) (field a 181 16) at src
  rw [encodeAt src n] at pre
  have use : Effect s t e a f y :=
    ⟨(wide out last).keep pre.write.data (.inr (by omega)),data,
      fun j left right => (out.keep j right).trans (old.keep j left),
      out.quiet.trans old.quiet,out.level.trans old.level⟩
  unfold update
  apply skip op
  apply skip step
  apply loadThen (check t _ _ sum (bound ready ok cfg))
  exact (FundSpec.check t _ 6032 Iff.rfl).map Iff.rfl (by rintro _ _ rfl;exact use)

end Program.FundIndex
