import BankReleaseVisit

namespace Program.BankReleaseLocation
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

def Matches (r : Raw) (loc : Venue.Tick.Location) :=
  byte r 82 = loc.side ∧ word r 83 = UInt64.ofNat (loc.page%2^64).toNat ∧
    byte r 91 = UInt8.ofNat loc.offset ∧ word r 92 = 1 ∧ 0 < word r 100

theorem exactRecord (input : Member u p xs ctx a v)
    (im : BankReleaseClass.Image u z ctx a v) :
    BytesAt z (recAt p xs) a.exec.data := by
  obtain ⟨_,_,fr⟩ := classification im
  have high := input.inputs.endRec
  have lo := input.inputs.pos.above
  have sep := input.inputs.sep
  have off : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
  exact FundEvent.move input.recData (fun j ge _ => fr.keep j (by omega) (.inr (by omega)))

theorem sameRecord (input : Member u p xs ctx a v)
    (im : BankReleaseClass.Image u z ctx a v) :
    TickPriorPage.matchesRecord z (recAt p xs) loc ↔ Matches a.exec loc := by
  have data := exactRecord input im
  have sz := input.recSize
  have side : z.readU8 (recAt p xs+82) = byte a.exec 82 := AccountImage.asByte data 82 (by omega)
  have atCell : z.readU8 (recAt p xs+91) = byte a.exec 91 := AccountImage.asByte data 91 (by omega)
  have num : z.readU64 (recAt p xs+83) = word a.exec 83 := OwnerRead.wordAt data 83 (by omega)
  have count : z.readU64 (recAt p xs+92) = word a.exec 92 := OwnerRead.wordAt data 92 (by omega)
  have gen : z.readU64 (recAt p xs+100) = word a.exec 100 := OwnerRead.wordAt data 100 (by omega)
  rw [TickPriorPage.matchesRecord,Matches,side,atCell,num,count,gen]

theorem mismatch (input : Member u p xs ctx a v) (ok : Allowed a v) (live : Active a v)
    (made : make p xs ctx a u = .ok () z) (bad : ¬ Matches a.exec (location a v)) :
    old p xs ctx u = .err 6023 z :=
  (TickPriorPage.prior input.inputs made ((current input).mpr ok.2.2) live).2
    (mt (sameRecord input (built input made)).mp bad)

theorem missing (input : Member u p xs ctx a v) (ok : Allowed a v) (live : Active a v)
    (made : make p xs ctx a u = .ok () z) (yes : Matches a.exec (location a v))
    (visit : TickVisit.Inputs (saved z ctx (recAt p xs)) ctx (recAt p xs) (ctx+240)
      e a.exec a.risk (location a v) tail visits page) (miss : RiskWire.lookup tail page = none) :
    ∃ w, old p xs ctx u = .err 6022 w :=
  TickPriorReceipt.absent input.inputs made ((current input).mpr ok.2.2) live visit
    ((sameRecord input (built input made)).mpr yes) miss

end Program.BankReleaseLocation
