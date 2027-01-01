import CancelDistinctStart

namespace Program.CancelDistinctRelease
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CancelAliasWindow (Window)
variable {s t u v w z bank : SvmState} {p len amount a : Ptr}
variable {xs : List SerializedAccSpec} {m n : Nat} {ip : Raw}
variable {i : Ptr} {k : Key}
open AccountView (dataPtr)
open CancelDistinctWindow (Passive)
open CancelIsolatedPath (prior)
variable {layout : Raw}
open CancelGateInput (rows)
open CancelEntryReached (Reached)
open CancelEntryAccount (Selected)
open CancelIsolatedIndex (cursor)
open CancelIsolatedBank (position)
open PlacementContext (base)
open CancelPriorBank (state)
open CancelPriorStart (before finish)
open CancelFinishAmount (total)
variable {height tail : Ptr} {e : Governance.Env} {corrected packed : Bool} {post : SvmState}
open GovernInput (after)
open CancelDistinctStart (retained started)
open CancelFinishBranch (release)
open CancelPriorReceipt (Accepted)

variable (got : Reached s t u p len height tail xs e packed)
    (sel : Selected s u v p xs e i)
include got sel
variable (pass : Passive xs) (room : 1672 ≤ v.stackSp.toNat)
    (pre : before p (base v) xs i (state v u p len xs i) = .ok () z)
include pass room pre

/-- A successful release implies a pending order. This excludes an
indexed prior and recovers the tighter stack bound after the keeper. -/
theorem through (ok : finish corrected packed p len tail i xs e s u (base v) z = .ok () post) :
    ∃ w n, Window s w p xs len (base v) n ∧ 864 ≤ w.stackSp.toNat ∧
      Accepted (position s p xs i) (rows s p xs).exec (rows s p xs).layout ∧
      release packed p len tail i xs e s (base v) w = .ok () post := by
  have enough : 808 ≤ v.stackSp.toNat := by omega
  obtain ⟨m,win,top⟩ := started got sel enough
  have fixed := CancelPriorBank.bank got sel enough
  have hi : (base v).toNat+424 = v.stackSp.toNat := (CancelPriorBank.started got sel enough).1.level
  obtain ⟨d,bound,later⟩ := CancelDistinctPrior.priorWindow pass top win fixed pre
  have preCtx := retained got sel later.view.frame
  obtain ⟨_,w,check,done⟩ := (CancelFinishBoth.split got preCtx).mp ok
  have start := win.view.frame.level
  change (base v).toNat + m = _ at start
  have depth := later.view.frame.level
  have via : ∃ k, Window s w p xs len (base v) k ∧ z.stackSp.toNat ≤ w.stackSp.toNat+336 := by
    rcases check with ⟨_,op⟩|⟨_,rfl⟩
    · obtain ⟨k,lim,fr,bits⟩ := CancelDistinctKeeper.kept
        (ip:=position s p xs i) (amount:=total (position s p xs i)) (z:=w)
        later (by omega) preCtx.position preCtx.size fixed.pos op
      have cost := fr.level
      exact ⟨_,CancelAliasWindow.effect later fr bits,by omega⟩
    · exact ⟨_,later,by omega⟩
  obtain ⟨n,last,keeper⟩ := via
  have ready := ((CancelFinishRelease.decision (retained got sel last.view.frame) fixed.pos).mp done).1
  obtain ⟨allowed,fr,_⟩ := CancelPriorReceipt.receipt fixed ready.2 pre
  have charged := fr.level
  have cost := CancelPriorGate.cost (state v u p len xs i) (dataPtr (cursor p xs i))
  change _ = (base v).toNat at charged
  exact ⟨w,n,last,by omega,allowed,done⟩

end Program.CancelDistinctRelease
