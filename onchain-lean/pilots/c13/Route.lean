import Visits

set_option autoImplicit false
namespace Pilot.RouteProof
open LeanSVM LeanSVM.Verify LeanSVM.Compiler LeanSVM.Compiler.CpiSafe
open LeanSVM.Compiler.CpiClear LeanSVM.Compiler.CpiContract LeanSVM.Compiler.LowerStackCell
open LeanSVM.Verify.CpiSafeBound LeanSVM.Verify.CpiSafeParse LeanSVM.Verify.CpiSafeEntry
open LeanSVM.Verify.CpiSafePda LeanSVM.Verify.CpiSafeSpl LeanSVM.Verify.VerifiedCpiHandler
open LeanSVM.Verify.CpiSafeRaw LeanSVM.Verify.CpiSafeSeeds LeanSVM.Compiler.CompileProofs
open Pilot.Before Pilot.CallProof Pilot.Visits

/-- The same handler observation for every intermediate state with the
original caller-slot record and sufficient source stack. -/
def Route [GuardCode] {α : Type} (s : SvmState) (budget : Nat) (act : SolanaM α) : Prop :=
  ∀ t : SvmState, t.callerSlots = s.callerSlots →
    AllocBound.frameTop callDepthCpi + 472 + budget ≤ t.stackSp.toNat →
    t.stackSp.toNat ≤ stackCell.toNat → Same (Seen cpiPriv) act t

variable [GuardCode] {s : SvmState} {α β : Type} {m : SolanaM α} {k : α → SolanaM β} {j n : Nat}

theorem advance (left : Step j m) (fit : j ≤ n) (right : ∀ a, Route s (n-j) (k a)) :
    Route s n (m >>= k) := by
  intro t slots low high
  refine quiet_bind left.quiet fun a u run record => ?_
  have shift := left.cost run (by omega)
  exact right a u (record.trans slots) (by omega) (by omega)

theorem pass (left : Step 0 m) (right : ∀ a, Route s n (k a)) :
    Route s n (m >>= k) := advance left (Nat.zero_le _) right

/-- An arbitrary continuation blind to the handler can follow the sole CPI,
including when the continuation itself refuses. -/
theorem tail (first : Route s n m) (last : ∀ a, Quiet (k a)) :
    Route s n (m >>= k) := by
  intro t slots low high
  change SolanaM.bind m k _ = setHandler _ (SolanaM.bind m k t)
  unfold SolanaM.bind
  rw [first t slots low high]
  cases run : m t with
  | err e u => rfl
  | ok a u => exact quiet_blind (last a) _ u

variable {tok a b c d amount domain : Ptr}

theorem deposit (old : Accounts [a,b,c,d,tok] s) :
    Route s n (Transfer.deposit tok a b c d
      (len s tok) (len s a) (len s b) (len s c) (len s d) amount) := by
  intro t slots lo hi
  exact depositSame old slots ⟨Nat.le_trans (Nat.le_add_right _ n) lo, hi⟩

theorem withdraw (old : Accounts [a,b,c,d,tok] s) :
    Route s n (Transfer.withdraw tok a b c d
      (len s tok) (len s a) (len s b) (len s c) (len s d) amount domain) := by
  intro t slots lo hi
  exact withdrawSame old slots ⟨Nat.le_trans (Nat.le_add_right _ n) lo, hi⟩

end Pilot.RouteProof
