import CancelWitnessAccess

namespace Program.CancelWitnessGate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput (Frame after)
open CollectSequence (bind)
open CancelWitnessTail (Clean)
open CancelWitnessAccess (run result)
open BankReleaseTail (Fresh flag)
open CancelGateInput (slots rows headers)
open CancelGateRaw (Required Runtime)
open AccountView (dataPtr)
open scoped Classical
variable {s t u : SvmState} {p len height margin extra : Ptr} {packed : Bool}
    {xs : List SerializedAccSpec} {used : Nat} {e : Governance.Env}

/-- Replacing the old access block preserves every successful gate
result and adds precisely these two marker checks and the extra flag. -/
theorem accepted (h : BankObserved.Input s p xs len) (fr : Frame s t used)
    (lo : 7 ≤ xs.length) :
    CancelWitness.access height (UInt64.ofNat xs.length) margin (accPtr p xs 6) packed t =
        .ok extra u ↔
      CancelGate.access height (UInt64.ofNat xs.length) margin packed t = .ok () u ∧
      Clean xs ∧ Fresh xs ∧ flag xs = extra := by
  change run p height margin xs packed t = .ok extra u ↔ _
  rw [CancelWitnessAccess.outcome h fr lo,CancelWitnessAccess.spec]
  have depth : height = 1 ↔ height.toNat = 1 := by rw [← UInt64.toNat_inj];rfl
  have cap : UInt64.ofNat xs.length ≤ 71 ↔ xs.length ≤ 71 := by
    rw [UInt64.le_iff_toNat_le,MakerRoute.countEq h.wire];rfl
  simp only [CancelGate.access,bind_ok_iff,OwnerContext.one,require_ok_iff,beq_iff_eq,
    decide_eq_true_eq,depth,cap,loadU8,rawLoadU8,SvmStep.ok.injEq,and_assoc,
    CancelWitnessAccess.finish]
  grind

theorem ordered (h : Runtime s p xs len e) (req : Required s p xs len) (fr : Frame s t used)
    (height : Ptr) (packed : Bool) :
    CancelWitness.access height (UInt64.ofNat xs.length) (dataPtr (slots p xs len).ma)
        (slots p xs len).order packed t =
      result xs height.toNat packed (byte (rows s p xs).ma 78) t := by
  have im := CancelGateInput.images (CancelGateRaw.input h req)
  have atMode : t.readU8 (dataPtr (slots p xs len).ma+78) = byte (rows s p xs).ma 78 :=
    AccountImage.asByte (after im.ma fr).bytes 78 (by rw [im.maSize];decide)
  change run p height (dataPtr (slots p xs len).ma) xs packed t = _
  rw [CancelWitnessAccess.outcome h.bank fr req.1,atMode]

/-- The ordered access and the existing header proof compose in both
directions without assuming unique or passive tails. -/
theorem ready (h : Runtime s p xs len e)
    (pre : headers p len xs s = .ok () t) (lo : 7 ≤ xs.length) :
    CancelWitness.access height (UInt64.ofNat xs.length) (dataPtr (slots p xs len).ma)
        (slots p xs len).order packed t = .ok extra u ↔
      CancelGateResult.Ready s p xs len height e packed ∧
      Clean xs ∧ Fresh xs ∧ flag xs = extra ∧ t = u := by
  have fixed := CancelGateRaw.fixed h lo
  obtain ⟨req,rules⟩ := fixed.iff.mp ⟨_,pre⟩
  have fr := fixed.frame _ pre
  have im := CancelGateInput.images (CancelGateRaw.input h req)
  have gate := CancelGateAccess.checked (t:=u) (after im.ma fr).bytes im.maSize
    height (UInt64.ofNat xs.length) packed
  rw [MakerRoute.countEq h.bank.wire] at gate
  change CancelWitness.access height (UInt64.ofNat xs.length) (dataPtr (slots p xs len).ma)
    (accPtr p xs 6) packed t = .ok extra u ↔ _
  rw [accepted h.bank fr lo,gate,CancelGateResult.Ready]
  simp only [req,rules,true_and]
  grind

end Program.CancelWitnessGate
