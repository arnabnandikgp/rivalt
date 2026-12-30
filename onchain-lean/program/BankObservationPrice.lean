import BankBoundaryPair

namespace Program.BankObservationPrice
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open BankWire BankTable BankAuthority BankActivationClock BankActivationResult
variable {s t u v : SvmState} {p q len mp sp ap feed clock code : Ptr}
    {xs : List SerializedAccSpec} {e : Env} {lookup : Derive} {keys : Nat → Key}
    {c : RiskWire.Clock} {m st a b f d : Raw}

/-! Distinguish an invalid observation from a valid price with too
much uncertainty. Invalid price has priority for every confidence. -/
def price (m a f : Raw) : Option Ptr :=
  let value := RiskWire.signed f.data 54 16
  if byte f 8 = 1 ∧ 0 < word f 46 ∧ field f 42 4 = field m 42 4 ∧ 0 < value ∧ value ≤ 10^15 then
    if read f.data 70 16 * 10000 ≤ value.toNat * read a.data 167 2 then none else some 6017
  else some 6016

theorem checked (im : BytesAt s p f.data) (snap : BytesAt s ap a.data)
    (market : BytesAt s mp m.data) (fs : f.data.length = 102)
    (sz : a.data.length = 243) (ms : m.data.length = 83) :
    ObservePrice.check mp ap p s = response s (price m a f) := by
  have flag : s.readU8 (p+8) = byte f 8 := AccountImage.asByte im 8 (by omega)
  have seq : s.readU64 (p+46) = word f 46 := OwnerRead.wordAt im 46 (by omega)
  have index := ObservePrice.id im market fs ms
  have base : (s.readU64 (p+62) = 0 ∧ 0 < s.readU64 (p+54) ∧
      s.readU64 (p+54) ≤ 1000000000000000) ↔
      (0 < RiskWire.signed f.data 54 16 ∧ RiskWire.signed f.data 54 16 ≤ 10^15) := by
    rw [RiskWire.signed,ObservePrice.wide im 54 (by omega)]
    exact ObservePrice.positive _ _
  have confidence := ObservePrice.numeric im snap fs sz
  rw [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq] at confidence
  simp only [ObservePrice.check,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,loadU32,rawLoadU32,
    loadU16,rawLoadU16,loadU8,rawLoadU8,flag,seq,SolanaM.require,Bool.and_eq_true,beq_iff_eq,
    decide_eq_true_eq,gt_iff_lt,index,and_assoc,price,base]
  by_cases good : byte f 8 = 1 ∧ 0 < word f 46 ∧ field f 42 4 = field m 42 4 ∧
      0 < RiskWire.signed f.data 54 16 ∧ RiskWire.signed f.data 54 16 ≤ 10^15
  · rw [ite_eq_left good,ite_eq_left good]
    have bounds := base.mpr good.2.2.2
    simp only [ObservePrice.Allowed,bounds.1,bounds.2.1,bounds.2.2,good.2.2.2.1,
      good.2.2.2.2,true_and] at confidence
    simp only [SolanaM.pure,confidence]
    split <;> rfl
  · rw [ite_eq_right good,ite_eq_right good];rfl

end Program.BankObservationPrice
