import BankReleaseArrive

namespace Program.BankReleaseRemain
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

open BankReleaseCarry

open BankReleaseWitness
open TickOldCell (saved)
open TickLocationImage (locationBytes)
variable {page : Key}

open BankReleaseLive

open BankReleaseVisit
variable {raw : Raw} {right : Ptr}

open BankReleaseLocation
variable {w' : SvmState}

open BankReleasePrior
open BankReleaseAfter

open BankReleasePrevious
open BankReleaseRun (units)
open BankReleaseOff (Funded Payment)

open BankReleaseAt
open ReleaseRequest (Book Resolved)
variable {acc : Ptr} {y' : SvmState}

open BankReleaseSnapshot
variable {mid dst : SvmState}

open BankReleaseOldView
open ReleaseNext (build loc onPage)
variable {req : Book}

open BankReleaseUpdated
variable {priorKey : Key}

open BankReleaseNewVisit
variable {dest : Venue.Tick.Location} {ptr : Ptr}

open BankReleaseLanding
variable {oldRaw : Raw} {oldAcc : Ptr}

open BankReleaseArrive

noncomputable def space (a : Accounts) (v : Portfolio.Row) : Nat := if _ : Active a v then 224 else 0

structure Remain (z y : SvmState) (ctx : Ptr) (n : Nat) : Prop where
  level : y.stackSp.toNat+n = z.stackSp.toNat
  quiet : traceOf y = traceOf z
  stable : ∀ j : Ptr, ctx.toNat+432 ≤ j.toNat → y.mem j = z.mem j

theorem inactive (input : After z p xs ctx a v) (off : ¬ Active a v)
    (op : Tick.after ctx (recAt p xs) (pp p xs) (riskAt p xs) left z = .ok () post) :
    Remain z post ctx 0 := by
  obtain ⟨quiet,keep⟩ := BankReleaseParent.preserved input off op
  obtain ⟨go,w,made,_⟩ := (TickAfter.decision input).mp op
  have no : orders a.pos = true ∨ v.leg.q = 0 := by unfold Active at off;grind
  rw [TickAfter.noPage input go made no] at op
  split at op
  · contradiction
  cases op
  have mem := updated input.pos input.widthOk input.prepared
  have image := ((TickMemberImage.decision mem left).2.2.1 _ made).2
  refine ⟨?_,quiet,keep⟩
  split at image
  · exact image.1.level
  split at image
  · exact image.1.level
  exact (off ⟨Bool.eq_false_iff.mpr (by assumption),by assumption⟩).elim

variable (h : RuntimePages s p xs len e keys addr)
    (ready : Ready s p xs len e keys) (pass : Through s t u z p xs len ctx e addr v)
include h ready pass

theorem stable (op : ReleaseBalance.after (layout p xs len) ctx left z = .ok () y') :
    Remain z y' ctx (space (rows s p xs) v) := by
  unfold space
  by_cases live : Active (rows s p xs) v
  · rw [dite_eq_left live]
    obtain ⟨_,_,_,_,_,acc,mid,dst,path⟩ := BankReleaseArrive.active h ready pass live op
    obtain ⟨f,_,_⟩ := BankReleaseNewVisit.data h ready pass live path.made
    have eff := path.nextPage.effect
    have high := BankReleaseOldView.top h.toPrevious pass.prep
    have low := path.oldPage.view.lo
    have l := f.level
    have lv := eff.level
    have pos : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
    have ptr : (ctx+424).toNat = ctx.toNat+424 := u64_add_ofNat_toNat_noWrap (k := 424) (by omega)
    rw [path.last]
    refine ⟨show dst.stackSp.toNat+224 = z.stackSp.toNat by omega,eff.trace.trans f.quiet,?_⟩
    intro j ge
    exact (MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)).trans
      ((eff.keep j (by omega) (.inr (by omega))).trans (f.keep j (by omega) (.inr (by omega))))
  · rw [dite_eq_right live]
    exact inactive (atPayment h.toPrevious ready pass).2.1 live op

theorem inputs :
    ReleaseBalance.Inputs t z (layout p xs len) ctx (rows s p xs).pos (rows s p xs).margin v := by
  have pay := (atPayment h.toPrevious ready pass).1
  have sh := ready.2.2.2.1
  have im := images h.wire h.id ready.1.1 sh (h.passive sh)
  have bank := signed pass.prep pass.kept
  have top := pass.prep.initial.frame.level
  rw [pass.prep.initial.level] at top
  have high := im.margin.above
  refine ⟨(after im.pos bank).bytes,im.ps,im.ms,pay.ready,pay.totals,?_⟩
  intro left y' done
  have keep := (stable h ready pass (left := left) done).stable
  exact FundEvent.move (after im.margin bank).bytes (fun j ge _ => keep j (by omega))

end Program.BankReleaseRemain
