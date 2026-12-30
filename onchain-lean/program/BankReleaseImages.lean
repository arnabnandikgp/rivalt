import BankReleaseMark

namespace Program.BankReleaseImages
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

open BankReleasePointers
open TickDirectory (Resolved)
variable {src dest : Site} {risk : Raw} {shard : Nat}

open BankReleaseDirectory (originSite destinationSite)
open BankReleaseLocation (Matches)

open WideMemory (value)
variable {cash fraction : Ptr} {leg : Rivalt.Risk.Leg} {mbr : Venue.Tick.Member}

open BankReleaseMark (Mark)

theorem initial (im : BankReleaseClass.Image u z ctx a v) (live : Active a v)
    (ok : TickMemberFunds.allowed (word a.pos 45) (word a.pos 149))
    (valid : Portfolio.valid v = true) :
    Mark z (ctx+240) (location a v)
      (TickMemberWeight.member v.leg (word a.pos 45) (word a.pos 149)) := by
  have data := im.2
  simp only [live.1,Bool.false_eq_true,ite_false,ite_eq_right live.2] at data
  obtain ⟨lim,amount⟩ := BankReleaseMark.limits ok (TickMemberWeight.bounds valid).1 live.2
    (CollectContribution.size valid)
  exact ⟨data.2.2,data.2.1,by rw [im.1];exact amount,lim⟩

theorem next {req : ReleaseRequest.Book} {width : Ptr}
    (h : ReleaseRequest.Resolved req) (im : BankReleaseUpdated.Image z mid ctx left width req)
    (live : ReleaseNext.onPage req) (paid : req.amount cash left right)
    (valid : Portfolio.valid req.x = true) :
    Mark mid (ctx+328) (ReleaseNext.loc req left width) (req.plan left).y := by
  have ok := ReleaseNext.cash h paid
  have small : TickMemberWeight.small (ReleasePayment.credit req.x).position :=
    (TickMemberWeight.bounds valid).2
  obtain ⟨lim,amount⟩ := BankReleaseMark.limits ok small live.2 (CollectContribution.size valid)
  rw [TickMemberWeight.member,ReleaseNext.fraction h] at lim amount
  obtain ⟨_,fields,data⟩ := BankReleaseUpdated.active h im live
  exact ⟨data,fields,by rw [im.1];exact amount,lim⟩

theorem savedMark (im : Mark mid (ctx+240) loc mbr) (hi : ctx.toNat+432 ≤ 0x400000000) (rec : Ptr) :
    Mark (saved mid ctx rec) (ctx+240) loc mbr := by
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have atGen : (ctx+240+19).toNat = (ctx+240).toNat+19 :=
    u64_add_ofNat_toNat_noWrap (k := 19) (by omega)
  apply BankReleaseMark.copy im (by omega)
  intro j _ _ out
  exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)

variable (h : BankReleaseCollection.Service s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
    (live : Active (rows s p xs) v)
    (route : Route s u z fin p xs ctx e addr v left priorKey page oldRaw raw oldAcc acc mid dst)
include h start live route

theorem oldMark :
    Mark z (ctx+240) (location (rows s p xs) v) (planAt s p xs e addr v left).x ∧
    (z.readU64 (ctx+240+19)).toNat = TickRule.generation (rows s p xs).exec := by
  obtain ⟨src,afterOld,made,eff,last⟩ := route.oldPage.route
  have input := BankReleaseMember.checked h.toMarket start.ready start.pass.prep h.roomMember
    (h.width start.ready)
  have im := BankReleaseClass.built input made
  have hi := BankReleaseOldView.top h.toPrevious start.pass.prep
  have low := start.pass.prep.step.site.view.lo
  have lv := (BankReleaseLive.fields im live).1.level
  have top : (saved src ctx (recAt p xs)).stackSp.toNat ≤ ctx.toNat :=
    show src.stackSp.toNat ≤ ctx.toNat by omega
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  have atGen : (ctx+240+19).toNat = (ctx+240).toNat+19 :=
    u64_add_ofNat_toNat_noWrap (k := 19) (by omega)
  have atPtr : (ctx+416).toNat = ctx.toNat+416 := u64_add_ofNat_toNat_noWrap (k := 416) (by omega)
  have ok := (BankReleaseClass.funded input).mpr start.pass.allowed.1
  have d := initial im live ok start.pass.prep.loaded.2
  have size : (rows s p xs).pos.data.length = 157 := input.inputs.pos.size
  have frac := (BankReleaseRecord.eight (rows s p xs).pos 149 (by omega)).2
  have mark := savedMark d hi (recAt p xs)
  rw [TickMemberWeight.member,frac] at mark
  rw [last]
  refine ⟨BankReleaseMark.afterLookup mark eff top (by omega) (by omega) (by omega) _,?_⟩
  have same : (afterOld.writeU64 (ctx+416) (AccountView.dataPtr oldAcc)).readU64 (ctx+240+19) =
      (saved src ctx (recAt p xs)).readU64 (ctx+240+19) := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j ge lt
    exact (MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)).trans
      (eff.keep j (by omega) (.inr (by omega)))
  rw [same,saved,SvmState.readU64_writeU64_same]
  exact OwnerImage.read64 (BankReleaseLocation.exactRecord input im) 100 (by rw [input.recSize];decide)

end Program.BankReleaseImages
