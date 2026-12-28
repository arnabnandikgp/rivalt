import FundFinalPlan

namespace Program.FundFinalHost
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan

def chosen (a f : Raw) (y : Int × Nat) :=
  decision (initial a) (config f) (FundDecision.price f) y.1 y.2 (validMark f (close a))

def output (t : RiskWire.Clock) (m a f x : Raw) (y : Int × Nat) (d : Decision) (seq : UInt64) : Final :=
  let idx := enc 16 d.index.ticks
  let number := encode 8 d.index.epoch
  let data := write64 (Wire.put a.data 181 (idx ++ number ++ enc 8 (next a f))) 230 seq
  let log := [134,79,94,217,14,226,241,93,7] ++ field m 42 4 ++ field a 197 16 ++
    encode 8 t.slot ++ enc 8 t.time ++ [d.reason] ++ field f (offset f) 72 ++
    encode 4 (config f).seconds ++ encode 2 (config f).cap ++ encode 4 y.2 ++ enc 16 y.1 ++
    field a 181 16 ++ enc 16 d.increment.ticks ++ enc 16 d.increment.remainder ++
    encode 16 d.increment.denominator ++ idx ++ enc 8 (next a f) ++ encode 8 seq.toNat
  ⟨{a with data},carry f a (next a f),{x with data := Wire.put x.data 42 (number ++ Creation.zeros 52)},log⟩

theorem image (c : RiskWire.Clock) (m a f x : Raw) (y : Int × Nat) (seq : UInt64) :
    output c m a f x y (chosen a f y) seq = result c m a f x y seq := by
  simp only [output,chosen,result,decision,FundFinalPlan.risk,reset,event,observation,header,
    FundSampleData.fraction,FundFinalPlan.reason,delta,FundDecision.due,index,initial,← List.append_assoc]

def Fields (a f : Raw) (d : Decision) :=
  (d.reason ≠ 0 ∨ FundDecision.price f ≤ limit) ∧ d.index.epoch < 2^64 ∧
    next a f < 2^63 ∧ Portfolio.within d.increment.ticks scale = true ∧
    Portfolio.within d.index.ticks scale = true

theorem fields (a f : Raw) (y : Int × Nat) :
    Fields a f (chosen a f y) ↔
      (FundFinalPlan.reason a f y ≠ 0 ∨ FundDecision.price f ≤ limit) ∧ epoch a+1 < 2^64 ∧
      next a f < 2^63 ∧ Portfolio.within (delta a f y).ticks scale = true ∧
      Portfolio.within (index a f y) scale = true := by
  change ((FundFinalPlan.reason a f y).toUInt8 ≠ 0 ∨ _) ∧ _ ↔ _
  rw [Ne,code];rfl

variable {a f x : Raw} {c : RiskWire.Clock} {requested : Nat} {y : Int × Nat}

theorem settled (ready : FundContext.Ready a f x) (d : Decision) :
    Epoch.settle (initial a) (config f) requested c.time.toNat (close a) (FundDecision.price f)
        y.1 y.2 (validMark f (int a 205 8)) = some d ↔
      requested = epoch a ∧ close a ≤ c.time.toNat ∧
      permitted (config f) c.time.toNat (close a) y.2 (validMark f (close a)) ∧
      d = chosen a f y := by
  rw [FundSettlement.settle,← FundFinalPlan.time ready];rfl

theorem valid (ok : DecisionOk c a f x y) (cfg : FundConfig.Valid f) :
    Portfolio.within (delta a f y).ticks scale = true := by
  have b := (bounds ok cfg).1
  simp only [Portfolio.within,scale,Bool.and_eq_true,decide_eq_true_eq];omega

theorem steps (m a f x : Raw) (t : RiskWire.Clock) (r : Nat) (out : Final) :
    finish t m a f x r = some out ↔
      (↑(config f).seconds ≤ int a 205 8 ∧ int a 205 8 ≤ t.time) ∧
      ∃ y d seq, Integrated a f x y ∧
        Epoch.settle (initial a) (config f) r t.time.toNat (close a) (FundDecision.price f)
          y.1 y.2 (validMark f (int a 205 8)) = some d ∧ Fields a f d ∧
        Transfer.next (word a 230) = some seq ∧ output t m a f x y d seq = out := by
  simp [finish,guard,Option.bind_eq_some_iff,Prod.exists,Fields,FundDecision.price,next,
    output,Integrated,FundContext.start,initial,epoch,close,-List.append_assoc,-List.cons_append]

theorem host (ready : FundContext.Ready a f x) (cfg : FundConfig.Valid f) (m : Raw) (out : Final) :
    finish c m a f x requested = some out ↔
      ∃ y seq, Plan c a f x requested y seq ∧ result c m a f x y seq = out := by
  rw [steps]
  constructor
  · rintro ⟨⟨_,now⟩,z,d,seq,observed,yes,flags,inc,rfl⟩
    obtain ⟨eq,_,grace,rfl⟩ := (settled (c := c) (y := z) ready d).mp yes
    obtain ⟨max,ep,bound,_,idx⟩ := (fields a f z).mp flags
    exact ⟨z,seq,⟨eq,⟨now,observed,grace,max⟩,idx,bound,ep,inc⟩,(image ..).symm⟩
  · rintro ⟨z,seq,⟨eq,ok,idx,bound,ep,inc⟩,rfl⟩
    have t := ok.1
    have stamp : close a ≤ c.time.toNat := by unfold close;omega
    exact ⟨⟨ready.2.1,t⟩,z,chosen a f z,seq,ok.2.1,
      (settled (c := c) (y := z) ready _).mpr ⟨eq,stamp,ok.2.2.1,rfl⟩,
      (fields a f z).mpr ⟨ok.2.2.2,ep,bound,valid ok cfg,idx⟩,inc,image ..⟩

end Program.FundFinalHost
