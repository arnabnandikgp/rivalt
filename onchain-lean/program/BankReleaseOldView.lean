import BankReleaseSnapshot

namespace Program.BankReleaseOldView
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
variable {loc : Venue.Tick.Location} {page : Key}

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

/-- The successful live lookup, including the selected physical page
and the exact caller visited set retained for the destination. -/
structure Seen (u z : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (ctx : Ptr)
    (e : Governance.Env) (a : Accounts) (v : Portfolio.Row) (tail : List Raw)
    (addr : RiskWire.Keys) (page : Key) (raw : Raw) (acc : Ptr) : Prop where
  key : Venue.Tick.pageKey e a.risk (Wire.read a.exec.data 79 2) (location a v) = some page
  selected : RiskWire.lookup tail page = some raw
  bytes : GovernInput.Image (CollectTable.input z) acc raw
  view : CollectView.View z ctx tail [page,addr.risk,addr.state]
  prior : TickOldCell.prior e a.exec a.risk (location a v) tail raw v.leg.q
    (Wire.read a.exec.data 100 8)
  route : ∃ mid dst, make p xs ctx a u = .ok () mid ∧
    CollectView.Effect (saved mid ctx (recAt p xs)) dst ctx 240 ∧
    z = dst.writeU64 (ctx+416) (AccountView.dataPtr acc)

variable (h : BankReleasePrevious.Service s p xs len e keys addr)
include h

theorem top (prep : Prepared s t u p xs len ctx e addr v) :
    ctx.toNat+432 ≤ 0x400000000 := by
  have level := prep.initial.frame.level
  rw [prep.initial.level] at level
  have hi := Nat.le_trans h.top (by decide : STACK_MEM_HI.toNat ≤ 0x400000000)
  omega

theorem seen (ready : Ready s p xs len e keys) (pass : Through s t u z p xs len ctx e addr v)
    (live : Active (rows s p xs) v) :
    ∃ page raw acc, Seen u z p xs ctx e (rows s p xs) v (witnesses s p xs) addr page raw acc := by
  have input := BankReleaseMember.checked h.toMarket ready pass.prep h.roomMember (h.width ready)
  obtain ⟨_,mid,made,im,_⟩ := (BankReleaseClass.prior input).mp pass.op
  obtain ⟨page,vis,win⟩ := BankReleasePrevious.visit h ready pass.prep pass.allowed live made im
  obtain ⟨_,k,raw,eq,sel,prior⟩ := pass.indexed live
  have key := TickOldCell.key vis
  have same := Option.some.inj (eq.symm.trans key)
  subst k
  have lv := pass.prep.bank.level
  have room := h.pageRoom
  obtain ⟨acc,dst,data,tab,eff,res⟩ := TickPriorReceipt.indexed input.inputs made
    ((current input).mpr pass.allowed.2.2) live vis sel (win _ sel).1 (win _ sel).2
    (by split at lv <;> omega)
  have last := ((res z).mp pass.op).2.2
  have f := pointer (s := dst) (top h pass.prep) 416 (by decide) (by decide)
    (AccountView.dataPtr acc)
  refine ⟨page,raw,acc,key,sel,?_,?_,prior,mid,dst,made,eff,last⟩
  · rw [last];exact CollectTable.moved f.2.1 data
  · rw [last];exact (carry tab f).1

theorem program (pass : Through s t u z p xs len ctx e addr v) :
    Address.Stored (CollectTable.input z) (z.readU64 ctx) e.runtime.clearing := by
  have hi := top h pass.prep
  have lo := pass.prep.step.site.view.lo
  have same : z.readU64 ctx = u.readU64 ctx := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j ge lt
    exact pass.kept.keep j (by omega) (.inl (by omega)) (.inl (by omega))
  rw [same]
  have bank := BankWithdrawalSlot.stable h.wire (signed pass.prep pass.kept)
  have init := BankWithdrawalSlot.stable h.wire pass.prep.bank
  exact CollectProgress.held (fun j ge => (bank j ge).trans (init j ge).symm) pass.prep.step.site.id

end Program.BankReleaseOldView
