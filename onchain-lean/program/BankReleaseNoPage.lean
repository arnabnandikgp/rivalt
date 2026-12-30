import BankReleaseReady

namespace Program.BankReleaseNoPage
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

open BankReleaseFrame
open WideMemory (value)
variable {lp : Ptr} {vault : Ptr}

open BankReleaseRegisters
open BankWithdrawalTable (segment)
open CollectPoolLocator (Located)
variable {m : Nat} {name : Key} {raw : Raw}

open BankReleaseLocator (ledger)
open CollectView (View)
variable {priorKey page : Key} {acc oldAcc : Ptr} {oldRaw : Raw} {mid dst : SvmState}

open BankReleaseCursor
open Portfolio CollectCharge

open BankReleaseDebit
variable {q : Ptr}

open BankReleaseCharge

open BankReleaseCollection (Service)
open ReleaseBranch (Mode)
variable {mode : Mode}

open BankReleasePlacement
open ReleaseReorder (different)
open TickPath (Site)
variable {src dest : Site} {cap : Ptr}

open BankReleaseReady (Members planAt)

variable (h : BankReleaseCollection.Service s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
include h start

theorem empty (off : ¬ Active (rows s p xs) v) :
    BytesAt fin (ctx+328) (ReleaseInactive.clear (orders (rows s p xs).pos)) ∧
    ReleaseChanged.present fin (ctx+240) = false := by
  have info := (atPayment h.toPrevious start.ready start.pass).2.1
  obtain ⟨made,frame⟩ := BankReleaseFrame.inactive info off start.afterTick
  have input := BankReleaseMember.checked h.toMarket start.ready start.pass.prep h.roomMember
    (h.width start.ready)
  obtain ⟨_,_,_,old,step⟩ := (BankReleaseClass.prior input).mp start.pass.op
  rw [dite_eq_right off] at step
  cases step
  obtain ⟨head,_,prior⟩ := TickMemberTag.classification old
  have lo := start.pass.prep.step.site.view.lo
  have hi := BankReleaseOldView.top h.toPrevious start.pass.prep
  have n := prior.level
  have first : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have second : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  constructor
  · have data := (BankReleaseUpdated.built (BankReleaseSnapshot.input h.toPrevious
      start.ready start.pass) (left := left) made).2
    unfold ReleaseInactive.clear
    split at data
    · rw [ite_eq_left (by assumption)]
      exact data.2
    · rw [ite_eq_right (by assumption)]
      split at data
      · exact data.2
      exact (off ⟨Bool.eq_false_iff.mpr (by assumption),by assumption⟩).elim
  · have same : fin.readU8 (ctx+240) = TickMemberTag.tag v.leg (orders (rows s p xs).pos) :=
      (frame.keep (ctx+240) (by omega) (.inl (by omega))).trans head
    rw [ReleaseChanged.present,same]
    exact Bool.eq_false_iff.mpr (fun yes => off ((TickMemberTag.indexed ..).mp (beq_iff_eq.mp yes)))

theorem members (off : ¬ Active (rows s p xs) v) :
    Members s fin p xs len ctx e addr v left .inactive := by
  have early := start.pass.allowed.2.2
  have lo := start.ready.1.1
  have sh := start.ready.2.2.2.1
  have im := images h.wire h.id lo sh (h.passive sh)
  have data := (after im.exec (bank h.toRuntimePages start)).bytes
  have space := BankReleaseCollection.room h start
  have high := (BankReleaseRegisters.high h.toRuntimePages start).2
  obtain ⟨low,hi,_⟩ := BankReleaseFrame.bounds h.toRuntimePages start
  have first : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have second : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  obtain ⟨info,domain,_⟩ := BankReleaseReady.metadata (addr := addr) (left := left)
    start.ready start.pass.allowed
  obtain ⟨clear,prev⟩ := empty h start off
  refine ⟨?_,BankReleaseCursor.inactive h.toRuntimePages start off,trivial⟩
  change ReleaseInactive.Input fin ctx (recAt p xs) _ _ _ _ _ _
  refine ⟨info,early.2,?_,⟨data,im.es,by omega⟩,clear,domain,by omega,prev,by omega,by omega⟩
  intro no
  change orders (rows s p xs).pos = false at no
  have zero : v.leg.q = 0 := Classical.byContradiction (fun ne => off ⟨no,ne⟩)
  exact ⟨zero,by change byte (rows s p xs).exec 81 = 0;rw [← early.1];simp [TickMemberTag.tag,no,zero]⟩

theorem input (off : ¬ Active (rows s p xs) v) :
    BankReleaseReady.Input s fin p xs len ctx e addr v left .inactive :=
  BankReleaseReady.build h start (members h start off) (fun _ _ => trivial)

end Program.BankReleaseNoPage
