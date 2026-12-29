import BankReleaseGuard

namespace Program.BankReleaseCarry
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseBoot BankReleaseSite
open BankReleasePrepare TickMemberRead
variable {ctx width n : Ptr} {e : Governance.Env} {addr : RiskWire.Keys}
    {v : Portfolio.Row} {a : Accounts} {b : ReleaseRoute.Slots} {z : SvmState}

open BankReleaseMember TickMemberTag

open BankReleaseClass
open scoped Classical
variable {left : Ptr}

variable {depth : Nat} {tail : List Raw} {visits : List Key} {rec : Ptr}

/-- Old membership may change its image, the visit word and a saved page pointer.
Keep the accounting registers, prepared row and caller bytes intact. -/
structure Kept (u z : SvmState) (ctx : Ptr) (depth : Nat) : Prop where
  level : z.stackSp.toNat+depth = u.stackSp.toNat
  trace : traceOf z = traceOf u
  keep : ∀ j : Ptr, u.stackSp.toNat ≤ j.toNat →
    (j.toNat < ctx.toNat+32 ∨ ctx.toNat+40 ≤ j.toNat) →
    (j.toNat < ctx.toNat+240 ∨ ctx.toNat+432 ≤ j.toNat) → z.mem j = u.mem j

theorem retained (f : TickMemberFrame.Frame u z (ctx+240) depth)
    (hi : ctx.toNat+432 ≤ 2^64) : Kept u z ctx depth := by
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  exact ⟨f.level,f.quiet,fun j ge _ out => f.keep _ ge (by omega)⟩

theorem row (f : Kept u z ctx depth) (lo : u.stackSp.toNat ≤ ctx.toNat)
    (hi : ctx.toNat+432 ≤ 2^64) (prior : CollectProgress.SlotData u (ctx+160) v) :
    CollectProgress.SlotData z (ctx+160) v := by
  have pos : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k := 160) (by omega)
  have same (j : Ptr) (le : j.toNat ≤ 48) :
      WideMemory.value z (ctx+160+j) = WideMemory.value u (ctx+160+j) := by
    have off : (ctx+160+j).toNat = (ctx+160).toNat+j.toNat := u64_add_toNat_noWrap (by omega)
    exact WideMemory.unchanged (by unfold WideMemory.Fits;omega)
      (fun k ge lt => f.keep k (by omega) (.inr (by omega)) (.inl (by omega)))
  have first := same 0 (by decide)
  rw [UInt64.add_zero] at first
  exact ⟨first.trans prior.checkpoint,(same 16 (by decide)).trans prior.trade,
    (same 32 (by decide)).trans prior.funding,(same 48 (by decide)).trans prior.debt⟩

theorem totals (f : Kept u z ctx depth) (lo : u.stackSp.toNat ≤ ctx.toNat)
    (hi : ctx.toNat+432 ≤ 2^64) (prior : CollectAdmission.Totals u ctx [v]) :
    CollectAdmission.Totals z ctx [v] := by
  have same (j : Ptr) (a : 80 ≤ j.toNat) (b : j.toNat ≤ 112) :
      WideMemory.value z (ctx+j) = WideMemory.value u (ctx+j) := by
    have off : (ctx+j).toNat = ctx.toNat+j.toNat := u64_add_toNat_noWrap (by omega)
    exact WideMemory.unchanged (by unfold WideMemory.Fits;omega)
      (fun k ge lt => f.keep k (by omega) (.inr (by omega)) (.inl (by omega)))
  refine ⟨prior.count,prior.order,prior.validRows,?_,?_,?_⟩
  · rw [same 80 (by decide) (by decide)];exact prior.due
  · rw [same 96 (by decide) (by decide)];exact prior.risk
  · rw [same 112 (by decide) (by decide)];exact prior.loss

theorem signed (prep : Prepared s t u p xs len ctx e addr v) (f : Kept u z ctx depth) :
    Frame s z ((1288 + (if v.leg.q = 0 then 0 else 48)) + depth) := by
  have level := prep.initial.frame.level
  rw [prep.initial.level] at level
  have top := prep.bank.level
  have n := f.level
  exact ⟨by omega,fun j ge => (f.keep j (by omega) (.inr (by omega))
    (.inr (by omega))).trans (prep.bank.keep j ge),f.trace.trans prep.bank.trace⟩

end Program.BankReleaseCarry
