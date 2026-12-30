import BankReleasePageSlot

namespace Program.BankReleasePointers
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseBoot BankReleaseSite
open BankReleasePrepare BankReleaseMember BankReleaseClass BankReleaseWitness
open BankReleaseAt BankReleaseSnapshot BankReleaseNewVisit BankReleaseArrive BankReleaseFunded
open BankReleaseReady (planAt Members)
open BankReleaseLocator (ledger)
open TickMemberRead
open TickPath (Site)
open TickOldCell (saved)
open TickLocationImage (locationBytes)
open BankReleaseLive (location)
open scoped Classical
variable {ctx left right rec member acc oldAcc ptr : Ptr} {e : Governance.Env} {addr : RiskWire.Keys}
    {v : Portfolio.Row} {a : Accounts} {z fin mid dst : SvmState} {tail : List Raw} {visits : List Key}
    {priorKey page : Key} {raw oldRaw : Raw} {loc : Venue.Tick.Location}

open BankReleasePageSlot

variable (h : BankReleaseCollection.Service s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
    (live : Active (rows s p xs) v)
    (route : Route s u z fin p xs ctx e addr v left priorKey page oldRaw raw oldAcc acc mid dst)
include h start live route


theorem late (i : Ptr) (range : i.toNat = 152 ∨ i.toNat = 416) :
    fin.readU64 (ctx+i) = mid.readU64 (ctx+i) ∧ mid.readU64 (ctx+i) = z.readU64 (ctx+i) := by
  have high := BankReleaseOldView.top h.toPrevious start.pass.prep
  have low := route.oldPage.view.lo
  have f := (BankReleaseNewVisit.data h.toRuntimePages start.ready start.pass live route.made).1
  have eff := route.nextPage.effect
  have lev := f.level
  have pos : (ctx+i).toNat = ctx.toNat+i.toNat := u64_add_toNat_noWrap (by omega)
  have member : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k := 328) (by omega)
  have last : (ctx+424).toNat = ctx.toNat+424 := u64_add_ofNat_toNat_noWrap (k := 424) (by omega)
  constructor
  · rw [route.last]
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt =>
      (MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)).trans
        (eff.keep j (by omega) (.inr (by omega))))
  · exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => f.keep j (by omega) (by omega))

theorem origin :
    fin.readU64 (ctx+416) = AccountView.dataPtr oldAcc ∧
    AccountView.dataPtr oldAcc = BankReleaseLocator.ptr p xs keys priorKey := by
  obtain ⟨src,afterOld,made,_,last⟩ := route.oldPage.route
  have input := BankReleaseMember.checked h.toMarket start.ready start.pass.prep h.roomMember
    (h.width start.ready)
  have im := BankReleaseClass.built input made
  obtain ⟨key,visit,win⟩ := BankReleasePrevious.visit h.toPrevious start.ready start.pass.prep
    start.pass.allowed live made im
  have eq := Option.some.inj ((TickOldCell.key visit).symm.trans route.oldPage.key)
  subst key
  have frame := BankReleaseFrame.kept h.toRuntimePages start
  have lo := start.pass.prep.step.site.view.lo
  have hi := BankReleaseOldView.top h.toPrevious start.pass.prep
  have atM : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have atC : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k := 152) (by omega)
  obtain ⟨form,data⟩ := BankReleaseLive.fields im live
  have gen := (BankReleaseLive.generation form (by omega) (recAt p xs) data).1
  have same : (saved src ctx (recAt p xs)).readU64 (ctx+152) = fin.readU64 (ctx+152) := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j ge lt
    exact (gen.keep j (by omega) (.inl (by omega))).trans
      (frame.keep j (by omega) (.inr (by omega)) (.inl (by omega))).symm
  have tab := BankReleaseCursor.located h.toRuntimePages start
  rw [← same] at tab
  obtain ⟨w,op⟩ := oldStep input start.pass.allowed live made start.pass.op
  have found := select visit tab route.oldPage.selected (win _ route.oldPage.selected) op
  have ptr : z.readU64 (ctx+416) = AccountView.dataPtr oldAcc := by
    rw [last,SvmState.readU64_writeU64_same]
  obtain ⟨a,b⟩ := late h start live route 416 (by decide)
  exact ⟨a.trans (b.trans ptr),ptr.symm.trans found⟩

theorem destination :
    fin.readU64 (ctx+424) = AccountView.dataPtr acc ∧
    AccountView.dataPtr acc = BankReleaseLocator.ptr p xs keys page := by
  have d := BankReleaseSnapshot.input h.toPrevious start.ready start.pass
  have step := (TickAfter.indexedPage d.data start.gate.2.1 route.made live).mp start.afterTick
  obtain ⟨ptr,w,op,eq,_⟩ := step
  obtain ⟨k,visit,win⟩ := BankReleaseNewVisit.lookup h.toRuntimePages start.ready start.pass
    live route.made route.oldPage.view
  have key := Option.some.inj ((BankReleaseNewVisit.key visit).symm.trans route.nextPage.derived)
  subst k
  have tab := BankReleaseCursor.located h.toRuntimePages start
  rw [(late h start live route 152 (by decide)).1] at tab
  have found := select visit tab route.nextPage.selected (win _ route.nextPage.selected) op
  have dest : fin.readU64 (ctx+424) = AccountView.dataPtr acc := by
    rw [route.last,SvmState.readU64_writeU64_same]
  have last : fin.readU64 (ctx+424) = ptr := by rw [eq,SvmState.readU64_writeU64_same]
  exact ⟨dest,dest.symm.trans (last.trans found)⟩

end Program.BankReleasePointers
