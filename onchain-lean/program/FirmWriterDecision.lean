import FirmInstalledWriter

namespace Program.FirmWriterDecision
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
open FirmReplace (replace)
open FirmInstalledWriter

variable (h : Input s b p book x e) (lenEq : len.toNat = x.length)
include h lenEq

theorem accepted : (replace e book x expected depth).isSome = true ↔
    ∃ t, FirmInstall.replace b p len expected depth s = .ok () t := by
  have run := complete (expected := expected) (depth := depth) h lenEq
  cases eq : FirmInstall.replace b p len expected depth s with
  | err code post =>
    rw [eq,Outcome] at run
    simp [run.1]
  | ok v post =>
    rw [eq,Outcome] at run
    obtain ⟨out,yes,_⟩ := run
    simp [yes]

theorem refused : replace e book x expected depth = none ↔
    ∃ code t, FirmInstall.replace b p len expected depth s = .err code t ∧
      OwnerEvents.traceOf t = OwnerEvents.traceOf s ∧
      OwnerReceipt.visible s (FirmInstall.replace b p len expected depth s) = s := by
  have run := complete (expected := expected) (depth := depth) h lenEq
  cases eq : FirmInstall.replace b p len expected depth s with
  | err code post =>
    rw [eq,Outcome] at run
    exact ⟨fun _ => ⟨code,post,rfl,run.2.1,rfl⟩,fun _ => run.1⟩
  | ok v post =>
    rw [eq,Outcome] at run
    obtain ⟨out,yes,_⟩ := run
    simp [yes]

end Program.FirmWriterDecision
