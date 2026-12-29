import BankReleaseLocator

namespace Program.BankReleaseCursor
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

theorem names (view : View fin ctx tail visits) {next : List Key}
    (same : ∀ k, k ∈ visits ↔ k ∈ next) : View fin ctx tail next := by
  refine ⟨view.lo,view.hi,view.tab,view.size,view.cap,view.distinct,?_,
    fun k hk => view.known _ ((same _).mpr hk)⟩
  intro j
  rw [view.tracked]
  exact exists_congr fun x => and_congr Iff.rfl (same _)

variable (h : RuntimePages s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
include h start

theorem located :
    Located (BankReleaseLocator.ptr p xs keys) (fin.readU64 (ctx+152)) (witnesses s p xs) := by
  have hi := BankReleaseOldView.top h.toPrevious start.pass.prep
  have lo := start.ready.1.1
  have pos : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k := 152) (by omega)
  have same : fin.readU64 (ctx+152) = t.readU64 (ctx+152) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt =>
      BankReleaseRegisters.retained h start j (by omega) (.inr ⟨by omega,by omega⟩))
  rw [same,start.pass.prep.initial.cursor]
  exact BankReleaseLocator.located h.wire h.canonical start.ready.2.2.1 (i := 7)
    (m := xs.length-7) (by decide) (by omega)

theorem inactive (off : ¬ Active (rows s p xs) v) :
    View fin ctx (witnesses s p xs) [addr.state,addr.risk] := by
  have prior := start.pass.prep.step.site.view
  have hi := BankReleaseOldView.top h.toPrevious start.pass.prep
  have f := BankReleaseFrame.kept h start
  have lo := prior.lo
  have step := (atPayment h.toPrevious start.ready start.pass).2.1
  have last := (BankReleaseFrame.inactive step off start.afterTick).2
  have input := BankReleaseMember.checked h.toMarket start.ready start.pass.prep h.roomMember
    (h.width start.ready)
  obtain ⟨_,_,_,im,op⟩ := (BankReleaseClass.prior input).mp start.pass.op
  rw [dite_eq_right off] at op
  cases op
  obtain ⟨_,n,frame⟩ := TickMemberTag.classification im
  have lv := frame.level
  have l := f.level
  have high : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have pos : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  have keep : Before u fin ctx := by
    refine ⟨by omega,?_,?_⟩
    · intro j ge
      change 0x400000000 ≤ j.toNat at ge
      exact f.keep j (by omega) (.inr (by omega)) (.inr (by omega))
    · intro j ge lt
      exact (last.keep j (by omega) (.inl (by omega))).trans
        (frame.keep j (by omega) (.inl (by omega)))
  exact names (carry prior keep).1 (fun k => by simp [or_comm])

theorem active (route : Route s u z fin p xs ctx e addr v left priorKey page oldRaw raw oldAcc acc mid dst) :
    View fin ctx (witnesses s p xs) [addr.state,addr.risk,priorKey,page] := by
  have hi := BankReleaseOldView.top h.toPrevious start.pass.prep
  have post := carry route.nextPage.view (pointer hi 424 (by decide) (by decide)
    (AccountView.dataPtr acc))
  rw [route.last]
  exact names post.1 (fun k => by simp only [List.mem_cons,List.not_mem_nil,or_false];grind)

end Program.BankReleaseCursor
