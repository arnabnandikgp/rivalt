import BankTermsOrigin

namespace Program.BankTermsWriters
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open BankSignedTerms BankWire BankAuthority
variable {n : Ptr} {ix : Bytes} {e : Env} {xs : List SerializedAccSpec} {keys : Nat → Key}
    {lookup : Derive} {before after : Raw}

theorem same (h : Terms ix n before) (eq : after.data = before.data) : Terms ix n after :=
  prefixEq h (by rw [eq])

theorem refresh (h : Terms ix n (row s p xs 4))
    (runtime : BankObservationRuntime.Runtime s p xs len e keys lookup)
    (count : xs.length = 6) (ok : Observe.entry p s = .ok () t) :
    Terms ix n (row t p xs 4) := by
  have stored := BankBoundaryReceipt.committed runtime count ok
  apply prefixEq h
  have eq := stored.same 0 (offset (row s p xs 4)) (.inl (by rw [Nat.zero_add];exact Nat.le_refl _))
  simp only [field,List.drop_zero] at eq
  exact eq

theorem sample (h : Terms ix n (row s p xs 6))
    (runtime : BankSampleRuntime.Sampler s p xs len e keys)
    (count : xs.length = 8) (ok : Fund.entry p s = .ok () t) :
    Terms ix n (row t p xs 6) := by
  obtain ⟨_,_,_,_,_,post⟩ := BankSampleDecision.accepted runtime (fun _ _ _ => h.cap) count ok
  rw [show row t p xs 6 = row s p xs 6 from post.preserved.sameRecord 6 (by omega) (by decide)]
  exact h

theorem carry (h : Terms ix n before) (len : before.data.length = 283)
    {a : Raw} {stop : Int} (out : after.data = (FundingWire.carry before a stop).data) :
    Terms ix n after := by
  apply prefixEq h
  have bound := h.valid.2.2.2.2.2.2.1
  have fit : offset before ≤ before.data.length := by rw [offset,h.count,len];omega
  rw [out]
  simp only [FundingWire.carry]
  split
  · have size : (before.data.take (offset before)).length = offset before := by
      rw [List.length_take,Nat.min_eq_left fit]
    simp only [Wire.put,List.append_assoc,List.take_left' size]
  · rfl

theorem finalize (h : Terms ix n (row s p xs 3))
    (runtime : BankFundRuntime.Finalizer s p xs len e keys)
    (count : xs.length ≠ 8) (ok : Fund.entry p s = .ok () t) :
    Terms ix n (row t p xs 3) := by
  obtain ⟨⟨sel,_,_⟩,_,out⟩ := BankFinalDecision.accepted runtime (fun _ _ => h.cap) count ok
  have size := sel.2.1
  subst len
  have body := BankFinalDecision.requires runtime sel ok
  have link := BankFinalize.linked (BankFundRuntime.links runtime sel body) h.cap
  exact carry h link.im.fs out.funding

end Program.BankTermsWriters
