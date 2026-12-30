import FundDecision

namespace Program.FundFinalPlan
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement

/-! Source-independent fields of a closing receipt. The event commits to
the mark read before carry, even when the next epoch gets a new mark. -/
def epoch (a : Raw) := Wire.read a.data 197 8
def close (a : Raw) := (int a 205 8).toNat
def next (a f : Raw) := int a 205 8 + (config f).seconds
def initial (a : Raw) : Rivalt.Funding.Index := ⟨epoch a,int a 181 16⟩
def reason (a f : Raw) (y : Int × Nat) :=
  why (config f) y.2 (validMark f (close a))
def delta (a f : Raw) (y : Int × Nat) := FundDecision.due f (close a) y
def index (a f : Raw) (y : Int × Nat) := int a 181 16 + (delta a f y).ticks

def header (c : RiskWire.Clock) (m a : Raw) :=
  [134,79,94,217,14,226,241,93,7] ++ field m 42 4 ++ field a 197 16 ++
    encode 8 c.slot ++ enc 8 c.time
def observation (a f : Raw) (y : Int × Nat) :=
  [(reason a f y).toUInt8] ++ field f (offset f) 72 ++ encode 4 (config f).seconds ++
    encode 2 (config f).cap ++ encode 4 y.2 ++ enc 16 y.1
def event (c : RiskWire.Clock) (m a f : Raw) (y : Int × Nat) (seq : UInt64) :=
  header c m a ++ observation a f y ++ field a 181 16 ++ FundSampleData.fraction (delta a f y) ++
    enc 16 (index a f y) ++ enc 8 (next a f) ++ encode 8 seq.toNat
def risk (a f : Raw) (y : Int × Nat) (seq : UInt64) :=
  {a with data := write64 (Wire.put a.data 181
    (enc 16 (index a f y) ++ encode 8 (epoch a+1) ++ enc 8 (next a f))) 230 seq}
def reset (a x : Raw) :=
  {x with data := Wire.put x.data 42 (encode 8 (epoch a+1) ++ Creation.zeros 52)}
def result (c : RiskWire.Clock) (m a f x : Raw) (y : Int × Nat) (seq : UInt64) : Final :=
  ⟨risk a f y seq,carry f a (next a f),reset a x,event c m a f y seq⟩

def Integrated (a f x : Raw) (y : Int × Nat) :=
  through (config f) (FundContext.start a f) (int a 205 8) (acc x) = some y
def DecisionOk (c : RiskWire.Clock) (a f x : Raw) (y : Int × Nat) :=
  int a 205 8 ≤ c.time ∧ Integrated a f x y ∧ FundDecision.Allowed f (close a) c.time.toNat y.2
def Plan (c : RiskWire.Clock) (a f x : Raw) (requested : Nat) (y : Int × Nat) (seq : UInt64) :=
  requested = epoch a ∧ DecisionOk c a f x y ∧ Portfolio.within (index a f y) scale = true ∧
  next a f < 2^63 ∧ epoch a+1 < 2^64 ∧ Transfer.next (word a 230) = some seq

variable {a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}

theorem time (h : FundContext.Ready a f x) : (close a : Int) = int a 205 8 := by
  have := h.2.1
  unfold close;omega

theorem code (a f : Raw) (y : Int × Nat) :
    (reason a f y).toUInt8 = 0 ↔ reason a f y = 0 := by
  unfold reason why FundReason.reason
  split <;> try split
  all_goals decide

theorem bounds (h : DecisionOk c a f x y) (cfg : FundConfig.Valid f) :
    (delta a f y).ticks.natAbs ≤ 10^21 ∧
    (delta a f y).remainder.natAbs < (delta a f y).denominator ∧
    (delta a f y).denominator < 2^126 := by
  by_cases yes : reason a f y = 0
  · obtain ⟨cover,mark⟩ := (covered ..).mp yes
    have pos : 0 < FundDecision.price f := by
      simp only [validMark,Bool.and_eq_true,decide_eq_true_eq] at mark
      unfold FundDecision.price;omega
    have price := h.2.2.2.resolve_left (fun no => no yes)
    have ok := FundClip.valid cfg h.2.1 cover pos price
    have small := FundClip.bounded ok
    have den := (FundClip.fits ok).2.2.1
    unfold delta FundDecision.due amount
    unfold reason at yes
    rw [ite_eq_left yes]
    rw [FundClip.host] at small
    exact ⟨small.1,small.2,by rw [← FundClip.host (z := ⟨config f,y.2,FundDecision.price f,y.1⟩)];exact den⟩
  · unfold delta FundDecision.due amount
    unfold reason at yes
    rw [ite_eq_right yes]
    decide

end Program.FundFinalPlan
