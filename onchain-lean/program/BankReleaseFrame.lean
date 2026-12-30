import BankReleaseFunded

namespace Program.BankReleaseFrame
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseBoot BankReleaseSite
open BankReleasePrepare BankReleaseMember BankReleaseClass BankReleaseWitness BankReleaseCarry
open BankReleasePrevious BankReleaseAt BankReleaseSnapshot BankReleaseNewVisit BankReleaseArrive
open BankReleaseFunded TickMemberRead
open scoped Classical
variable {ctx left right : Ptr} {e : Governance.Env} {addr : RiskWire.Keys} {v : Portfolio.Row}
    {a : Accounts} {z fin : SvmState} {depth : Nat} {tail : List Raw} {visits : List Key}

noncomputable def AfterCost (a : Accounts) (v : Portfolio.Row) :=
  Cost a v + BankReleaseRemain.space a v

theorem inactive (input : BankReleaseAfter.After z p xs ctx a v) (off : ¬ Active a v)
    (op : Tick.after ctx (recAt p xs) (pp p xs) (riskAt p xs) left z = .ok () fin) :
    TickAfter.make ctx (pp p xs) left (stride a) z = .ok () fin ∧
    TickMemberFrame.Frame z fin (ctx+328) 0 := by
  obtain ⟨go,mid,made,_⟩ := (TickAfter.decision input).mp op
  have no : orders a.pos = true ∨ v.leg.q = 0 := by unfold Active at off;grind
  rw [TickAfter.noPage input go made no] at op
  split at op
  · contradiction
  cases op
  have mem := updated input.pos input.widthOk input.prepared
  have image := ((TickMemberImage.decision mem left).2.2.1 _ made).2
  refine ⟨made,?_⟩
  split at image
  · exact image.1
  split at image
  · exact image.1
  exact (off ⟨Bool.eq_false_iff.mpr (by assumption),by assumption⟩).elim

variable (h : RuntimePages s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
include h start

theorem kept : Kept u fin ctx (AfterCost (rows s p xs) v) := by
  have early := start.pass.kept
  have late := BankReleaseRemain.stable h start.ready start.pass start.afterTick
  have m := early.level
  have n := late.level
  have dep := start.pass.prep.step.site.view.lo
  have top := BankReleaseOldView.top h.toPrevious start.pass.prep
  have x : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  refine ⟨by unfold AfterCost;omega,late.quiet.trans early.trace,?_⟩
  intro j ge mask out
  refine Eq.trans ?_ (early.keep j ge mask out)
  by_cases live : Active (rows s p xs) v
  · obtain ⟨_,_,_,_,_,_,mid,dst,route⟩ :=
      BankReleaseArrive.active h start.ready start.pass live start.afterTick
    obtain ⟨f,_,_⟩ := BankReleaseNewVisit.data h start.ready start.pass live route.made
    have eff := route.nextPage.effect
    have l := f.level
    have ptr : (ctx+424).toNat = ctx.toNat+424 := u64_add_ofNat_toNat_noWrap (k := 424) (by omega)
    rw [route.last]
    exact (MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)).trans
      ((eff.keep j (by omega) mask).trans (f.keep j (by omega) (by omega)))
  · have data := (atPayment h.toPrevious start.ready start.pass).2.1
    exact (inactive data live start.afterTick).2.keep j (by omega) (by omega)

theorem bank :
    Frame s fin ((1288+(if v.leg.q = 0 then 0 else 48))+AfterCost (rows s p xs) v) :=
  signed start.pass.prep (kept h start)

theorem bounds : fin.stackSp.toNat ≤ ctx.toNat ∧ ctx.toNat+432 ≤ 0x400000000 ∧
    fin.stackSp.toNat % 8 = 0 ∧ fin.stackSp.toNat + 1896 ≥ s.stackSp.toNat := by
  have low := start.pass.prep.step.site.view.lo
  have align := h.aligned
  have lev := (kept h start).level
  have k := (bank h start).level
  refine ⟨by omega,BankReleaseOldView.top h.toPrevious start.pass.prep,?_⟩
  unfold AfterCost Cost BankReleaseRemain.space at k
  split at k <;> split at k <;> omega

end Program.BankReleaseFrame
