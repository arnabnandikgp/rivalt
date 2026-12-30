import FirmAfterScan

namespace Program.FirmInstalledWriter
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage FundChunk
open FirmRule
open MakerInitRule (part)
variable {s t u : SvmState} {b p q clk : Ptr} {i n : Nat} {book : Raw} {x y : Bytes}
    {e : FirmRule.Env} {depth : Ptr} {lo hi : Nat}

open FirmDecode (readBounds)
open MakerClock (ptr start stamp)
variable {expected len : Ptr}

open FirmAfterScan (Input)
open FirmReplace (replace image)
open OwnerEvents (traceOf)

def Outcome (s : SvmState) (b : Ptr) (e : Env) (book : Raw) (x : Bytes) (expected depth : Ptr) :
    SvmStep Unit → Prop
  | .ok _ t => ∃ out, replace e book x expected depth = some out ∧
      FirmInstalled.Installed book out x depth ∧ Chunk (stamp s) t b 1750 out.data ∧
      traceOf t = traceOf s
  | .err _ t => replace e book x expected depth = none ∧ traceOf t = traceOf s ∧
      (t = s ∨ t = stamp s)

theorem complete (h : Input s b p book x e) (lenEq : len.toNat = x.length) :
    Outcome s b e book x expected depth (FirmInstall.replace b p len expected depth s) := by
  rw [FirmStructural.complete h.data lenEq]
  by_cases fits : FirmLengths.ready x
  · rw [ite_eq_left fits]
    have wide : 56 ≤ x.length := by
      unfold FirmLengths.ready FirmDecode.size at fits
      rw [List.length_drop] at fits
      omega
    cases pass : readBounds (x.drop 56) with
    | none =>
      exact ⟨by simp [replace,guard,wide,pass],rfl,.inl rfl⟩
    | some pair =>
      obtain ⟨lo,hi⟩ := pair
      rw [FirmEvaluate.run]
      have frame := (FirmAfterScan.clock h).2.2
      rcases FirmAfterScan.outcome (expected := expected) (depth := depth) h pass with
        ⟨yes,t,ok,written⟩|⟨no,err⟩
      · rw [ok,Outcome]
        have step := FirmReplace.decision.mpr ⟨wide,lo,hi,pass,yes,
          (rfl : image e book x depth lo hi = _)⟩
        exact ⟨_,step,FirmInstalled.installed h.sz step,written,written.write.quiet.trans frame.trace⟩
      · rw [err,Outcome]
        exact ⟨by simp [replace,guard,wide,pass,no],frame.trace,.inr rfl⟩
  · rw [ite_eq_right fits,Outcome]
    have no : replace e book x expected depth = none := by
      cases test : replace e book x expected depth with
      | none => rfl
      | some out =>
        obtain ⟨_,_,_,pass,_⟩ := FirmReplace.decision.mp test
        exact (fits (FirmDecode.fit pass).1).elim
    exact ⟨no,rfl,.inl rfl⟩

end Program.FirmInstalledWriter
