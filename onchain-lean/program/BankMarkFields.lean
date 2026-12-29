import BankSlices

namespace Program.BankMarkFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open BankWire BankTable BankAuthority BankObservationRuntime BankBoundary
variable {s t u v : SvmState} {p q len size : Ptr} {xs ys : List SerializedAccSpec}
    {e e' : Env} {lookup lookup' : Derive} {keys keys' : Nat → Key}
    {m st a b f r d : Raw} {i j n k : Nat}
open BankSlices

/-! The risk consumer decodes a signed 128-bit price, an unsigned
publication slot and signed publication time. Preserve all three field
interpretations through the two writes to the snapshot. -/
structure Published (f r : Raw) : Prop where
  price : RiskWire.signed r.data 135 16 = RiskWire.signed f.data 54 16
  slot : read r.data 119 8 = read f.data 86 8
  time : RiskWire.signed r.data 127 8 = RiskWire.signed f.data 94 8

theorem published (update : BankRefreshFields.Updated m st a f r) (fs : f.data.length = 102) :
    Published f r := by
  have part : field r 119 16 = field f 86 16 :=
    (splitAt (n := 40) (k := 16) (x := asBytes f.account.key ++ field f 46 8)
      (y := field f 86 16) (by simp [asBytes,field,width,fs])
      (by simp [field,fs]) update.source).2
  exact ⟨signed (slice update.price 0 16 (by decide)),congrArg decode (slice part 0 8 (by decide)),
    signed (slice part 8 8 (by decide))⟩

theorem stored (bound : boundary b = snapshot e r) (size : r.data.length = 243)
    (lo : 0 ≤ e.clock.time) (hi : e.clock.time < 2^63) :
    FundingWire.int b (FundingWire.offset b) 16 = RiskWire.signed r.data 135 16 ∧
    FundingWire.int b (FundingWire.offset b+16) 8 = RiskWire.signed r.data 127 8 ∧
    FundingWire.int b (FundingWire.offset b+24) 8 = e.clock.time := by
  unfold boundary snapshot at bound
  have vals := (splitAt (n := 32) (k := 40) (by simp [field,width,size])
    (by simp [field,size]) bound).1
  obtain ⟨pair,stamp⟩ := splitAt (n := 24) (k := 8) (by simp [field,size]) (width ..) vals
  obtain ⟨price,time⟩ := splitAt (n := 16) (k := 8) (by simp [field,size]) (by simp [field,size]) pair
  exact ⟨signed price,signed time,BankSlices.clock lo hi stamp⟩

end Program.BankMarkFields
