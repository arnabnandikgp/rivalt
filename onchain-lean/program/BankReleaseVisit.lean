import BankReleaseLive

namespace Program.BankReleaseVisit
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

def Response (z : SvmState) (ctx rec member : Ptr) (e : Governance.Env) (a : Accounts)
    (loc : Venue.Tick.Location) (page : Key) :=
  Address.result (TickAddress.search z ctx rec member) (TickAddress.buffer z+88) = some page ∧
  ∀ w, TickAddress.search z ctx rec member = .ok 0 w →
    e.derive (TickHeader.seeds a.risk (Wire.read a.exec.data 79 2) loc) =
      some (page,w.readU8 (TickAddress.buffer z+120))

theorem linked (ready : Ready s p xs len e keys) :
    field (rows s p xs).exec 75 4 = field (rows s p xs).risk 42 4 := by
  have h := BankReleaseAuthority.spec.mpr ready.2.2.2.2
  have r := h.2.2.2.2.2.1
  exact ready.2.2.2.2.2.2.1.trans r.2.1.2.symm

theorem inputs (h : BankReleaseGuard.Service s p xs len e keys addr)
    (ready : Ready s p xs len e keys) (prep : Prepared s t u p xs len ctx e addr v)
    (ok : Allowed (rows s p xs) v) (live : Active (rows s p xs) v)
    (im : BankReleaseClass.Image u z ctx (rows s p xs) v)
    (room : 1560 ≤ s.stackSp.toNat)
    (resp : Response (saved z ctx (recAt p xs)) ctx (recAt p xs) (ctx+240) e (rows s p xs)
      (location (rows s p xs) v) page) :
    TickVisit.Inputs (saved z ctx (recAt p xs)) ctx (recAt p xs) (ctx+240) e
      (rows s p xs).exec (rows s p xs).risk (location (rows s p xs) v)
      (witnesses s p xs) [addr.risk,addr.state] page := by
  have sh := ready.2.2.2.1
  have lo := ready.1.1
  have src := BankWithdrawalSlot.image h.wire (i := 5) (by omega) sh.record.original
    (h.passive sh 5 (by decide) (by decide))
  have high : 0x400000000 ≤ (recAt p xs).toNat := src.above
  have frame := prep.initial.frame.level
  rw [prep.initial.level] at frame
  have top := Nat.le_trans h.top (by decide : STACK_MEM_HI.toNat ≤ 0x400000000)
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  obtain ⟨made,data⟩ := fields im live
  obtain ⟨f,locationData⟩ := generation made (by omega) (recAt p xs) data
  obtain ⟨tab,pid,stable⟩ := BankReleaseLive.table f prep.step.site.view (by omega)
  have member := BankReleaseMember.checked h.toMarket ready prep h.roomMember (h.width ready)
  have l := f.level
  have n := prep.bank.level
  refine ⟨tab,by split at n <;> omega,?_,?_,high,member.recSize,linked ready,locationData,
    by omega,range ok live,resp.1,resp.2⟩
  · rw [pid];exact CollectProgress.held stable prep.step.site.id
  · exact FundEvent.move member.recData (fun j ge _ => stable j (by change 0x400000000 ≤ _;omega))

end Program.BankReleaseVisit
