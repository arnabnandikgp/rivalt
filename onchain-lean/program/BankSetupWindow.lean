import BankSetupTerms

namespace Program.BankSetupWindow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open ObserveTerms ObserveFundHost
variable {n : Ptr} {ix : Bytes} {b k : UInt8} {e : Env} {r fund prev st : Raw}

theorem accumulator (img : prev.data = ObserveFundRecord.record m k true) :
    word prev 42 = 0 ∧ acc prev = ⟨0,0,0,0,0⟩ ∧ read prev.data 102 48 = 0 := by
  have tail : prev.data.drop 42 = Creation.zeros 108 := by
    rw [img,ObserveFundRecord.record,← ObserveFundRecord.widthHeader m k true,List.drop_left];rfl
  have empty (i w : Nat) :
      (prev.data.drop (42+i)).take w = ((Creation.zeros 108).drop i).take w := by
    rw [← tail,List.drop_drop]
  refine ⟨?_,BankFundReset.reset ?_,?_⟩
  · unfold word Wire.read
    rw [empty 0 8];rfl
  · unfold field
    rw [empty 8 52];rfl
  · unfold Wire.read
    rw [empty 60 48];rfl

theorem snapshot (size : a.data.length = 243)
    (blank : read a.data 181 24 = 0) (bound : deadline e ix < 2^63)
    (img : r.data = (ObserveFundHost.change a e ix).data) :
    r.data.length = 243 ∧ byte r 10 = 2 ∧ int r 181 16 = 0 ∧ word r 197 = 0 ∧
    int r 205 8 = deadline e ix := by
  let profile := Wire.put a.data 10 [2]
  have fits : 10 + [(2 : UInt8)].length ≤ a.data.length := by rw [size];decide
  have len : profile.length = 243 := (overwrite _ _ _ fits).1.trans size
  have hi : 205+(encode 8 (deadline e ix)).length ≤ profile.length := by rw [width,len];decide
  have image : r.data = Wire.put profile 205 (encode 8 (deadline e ix)) := img
  have kept (i w : Nat) (lo : 11 ≤ i) (endAt : i+w ≤ 205) :
      read r.data i w = read a.data i w := by
    rw [image,disjointPut _ _ _ _ _ hi (.inl endAt)]
    exact disjointPut _ _ _ _ _ fits (.inr lo)
  have atIndex : read a.data 181 16 = 0 := by
    simp only [Wire.read] at blank ⊢
    rw [show 24 = 16+8 from rfl,List.take_add,ObserveTerms.zero] at blank
    exact blank.1
  have atEpoch := ((ObserveTerms.empty _).mp blank).2.2
  refine ⟨by rw [image,(overwrite _ _ _ hi).1,len],?_,?_,?_,?_⟩
  · have placed : (profile.drop 10).take 1 = [2] := (overwrite _ _ _ fits).2.2.1
    rw [byte,image,disjointPut _ _ _ _ _ hi (.inl (by decide)),Wire.read,placed];rfl
  · rw [int,RiskWire.signed,kept 181 16 (by decide) (by decide),atIndex];rfl
  · rw [word,kept 197 8 (by decide) (by decide),atEpoch];rfl
  · rw [int,RiskWire.signed,image,read_put _ _ _ _ (by omega) (by omega)]
    split <;> omega

end Program.BankSetupWindow
