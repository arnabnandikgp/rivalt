import CollectRow

namespace Program.CollectRates
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio CashWire OwnerImage ActivateProof CollectRow

/-! Read the final bound check on the selected risk record. The
model multiplies the stored signed price by one million. -/
def check (a : Ptr) : SolanaM Unit := do
  let initial ← loadU16 a 177
  let maint ← loadU16 a 179
  let price ← loadU64 a 135
  SolanaM.require (initial <= 10000 && maint < 10000 && maint <= initial &&
    price > 0 && price <= 1000000000000000 && (← loadU64 a 143) == 0 &&
    Activate.inRange (← loadU64 a 181) (← loadU64 a 189) 0x35c9adc5dea00000 0x36) 6007

theorem price (lo hi : UInt64) :
    (0 < lo ∧ lo ≤ 1000000000000000 ∧ hi = 0) ↔ 0 < pair lo hi ∧ pair lo hi ≤ 10^15 := by
  have l := lo.toNat_lt
  have h := hi.toNat_lt
  simp only [pair,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,← UInt64.toNat_inj,
    UInt64.toNat_zero,show (1000000000000000:UInt64).toNat = 10^15 by rfl]
  split <;> omega

theorem checked {s : SvmState} {p : Ptr} {a : Raw} (im : BytesAt s p a.data)
    (size : a.data.length = 243) (t : SvmState) :
    check p s = .ok () t ↔ ActivateBounds.Valid a ∧ t = s := by
  have val : RiskWire.signed a.data 135 16 = pair (s.readU64 (p+135)) (s.readU64 (p+143)) :=
    ActivateBounds.signed im 135 (by omega)
  have idx : RiskWire.signed a.data 181 16 = pair (s.readU64 (p+181)) (s.readU64 (p+189)) :=
    ActivateBounds.signed im 181 (by omega)
  have init : (s.readU16 (p+177)).toNat = Wire.read a.data 177 2 := OwnerRead.read16 im 177 (by omega)
  have maint : (s.readU16 (p+179)).toNat = Wire.read a.data 179 2 := OwnerRead.read16 im 179 (by omega)
  have pr := price (s.readU64 (p+135)) (s.readU64 (p+143))
  simp [check,bind_ok_iff,require_ok_iff,ActivateBounds.Valid,ActivateProof.index,val,idx,
    Portfolio.within,Portfolio.priceLimit,UInt16.lt_iff_toNat_lt,UInt16.le_iff_toNat_le,init,maint,
    show (10000:UInt16).toNat = 10000 by rfl,and_assoc]
  grind

def row (m a : Raw) (i : Nat) : Row :=
  ⟨RiskWire.marketAt m i,RiskWire.readLeg m i,RiskWire.signed a.data 135 16 * quantum,
    RiskWire.signed a.data 181 16,Wire.read a.data 177 2,Wire.read a.data 179 2⟩

theorem valid (m a : Raw) (i : Nat) : ActivateBounds.Valid a ↔ Rates (row m a i) := by
  simp only [ActivateBounds.Valid,Rates,Portfolio.within,Bool.and_eq_true,decide_eq_true_eq]
  simp only [row,Portfolio.quantum,Portfolio.priceLimit]
  omega

theorem selected {rt : CashAccounts.Runtime} {now : RiskWire.Clock} {domain : CashAccounts.Key}
    {xs : List Raw} {keys : RiskWire.Keys} {m a : Raw} {i : Nat} {x : Row}
    (find : RiskWire.lookup xs keys.risk = some a)
    (load : RiskWire.load rt now domain xs keys (RiskWire.marketAt m i) (RiskWire.readLeg m i) = some x) :
    x = row m a i := by
  simp [RiskWire.load,Option.bind_eq_some_iff,guard,find] at load
  unfold row
  grind

end Program.CollectRates
