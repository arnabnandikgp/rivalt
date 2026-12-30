import BankActivationClock

namespace Program.BankActivationLimit
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire Governance OwnerImage
variable {s t : SvmState} {p clock rev code : Ptr} {a st : Raw} {c : RiskWire.Clock}
open BankActivationClock

/-! Price scaling is checked before the economic price, index and
margin limits. Classify arithmetic overflow independently of sign. -/
def bounds (a : Raw) : Option Ptr :=
  let price := RiskWire.signed a.data 135 16
  let scaled := price * 10^6
  if -(2^127) ≤ scaled ∧ scaled < 2^127 then
    if 0 < price ∧ price ≤ 10^15 ∧
        Portfolio.within (RiskWire.signed a.data 181 16) Portfolio.priceLimit = true ∧
        read a.data 179 2 < 10000 ∧ read a.data 179 2 ≤ read a.data 177 2 ∧
        read a.data 177 2 ≤ 10000 then none else some 6007
  else some 6010

theorem limits (im : BytesAt s p a.data) (size : a.data.length = 243) :
    ActivateBounds.check p s = response s (bounds a) := by
  have val : RiskWire.signed a.data 135 16 =
      ActivateProof.pair (s.readU64 (p+135)) (s.readU64 (p+143)) := ActivateBounds.signed im 135 (by omega)
  have scale := ActivateProof.price (s.readU64 (p+135)) (s.readU64 (p+143))
  rw [← val] at scale
  let test := Activate.inRange (s.readU64 (p+135)) (s.readU64 (p+143)) 0xc69b5a63f9a49c2c 0x8637bd05af6
  unfold bounds
  dsimp only
  by_cases fit : test = true
  · rw [ite_eq_left (scale.mp fit)]
    by_cases valid : 0 < RiskWire.signed a.data 135 16 ∧ RiskWire.signed a.data 135 16 ≤ 10^15 ∧
        Portfolio.within (RiskWire.signed a.data 181 16) Portfolio.priceLimit = true ∧
        read a.data 179 2 < 10000 ∧ read a.data 179 2 ≤ read a.data 177 2 ∧
        read a.data 177 2 ≤ 10000
    · rw [ite_eq_left valid]
      exact (ActivateBounds.checked im size s).mpr ⟨valid,rfl⟩
    · rw [ite_eq_right valid]
      have no := mt (ActivateBounds.checked im size s).mp (fun pair => valid pair.1)
      unfold test at fit
      simp only [ActivateBounds.check,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,loadU16,rawLoadU16,
        SolanaM.require,fit,ite_true,SolanaM.pure] at no ⊢
      split at no
      · exact False.elim (no rfl)
      next fail => rw [ite_eq_right fail];rfl
  · rw [ite_eq_right (mt scale.mpr fit)]
    unfold test at fit
    simp only [ActivateBounds.check,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,SolanaM.require,
      ite_eq_right fit,SolanaM.fail]
    rfl

def ordinary (c : RiskWire.Clock) (a : Raw) (rev : UInt64) : Option Ptr :=
  (profile a rev).or ((window c a).or (bounds a))

theorem checked (h : ActivateOrdinary.Context s p a c) (rev : UInt64) :
    Activate.ordinary p rev s =
      match profile a rev with
      | some code => .err code s
      | none => response (ActivateOrdinary.result s) ((window c a).or (bounds a)) := by
  have alloc : stackAlloc 40 s = .ok (ObserveMarkRoute.ptr s) (ObserveMarkRoute.start s) := rfl
  obtain ⟨call,vals,frame⟩ := ActivateOrdinary.clock h
  have im := OwnerScratch.keepInput h.snap h.above (GovernInput.below frame)
  have ok : Owner.check true (ActivateOrdinary.result s) = .ok () (ActivateOrdinary.result s) := rfl
  rw [ActivateOrdinary.parts]
  simp only [ActivateOrdinary.step,Bind.bind,SolanaM.bind,profileStep h.snap h.size]
  cases profile a rev with
  | some => rfl
  | none =>
    simp only [response,alloc,call,beq_self_eq_true,ok,windowStep im h.size vals]
    cases window c a with
    | some => rfl
    | none => exact limits im h.size

end Program.BankActivationLimit
