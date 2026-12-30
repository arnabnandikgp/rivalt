import BankReleaseIndexed

namespace Program.BankReleasePrior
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

open BankReleaseIndexed

def Valid (e : Governance.Env) (a : Accounts) (v : Portfolio.Row) (tail : List Raw) :=
  Matches a.exec (location a v) ∧ ∃ page raw,
    Venue.Tick.pageKey e a.risk (Wire.read a.exec.data 79 2) (location a v) = some page ∧
    RiskWire.lookup tail page = some raw ∧
    TickOldCell.prior e a.exec a.risk (location a v) tail raw v.leg.q
      (Wire.read a.exec.data 100 8)

def Window (s : SvmState) (raw : Raw) :=
  raw.data.length = 4393 ∧
    ∀ acc, GovernInput.Image (CollectTable.input s) acc raw → acc.toNat+4481 < 2^64

theorem absent (visit : TickVisit.Inputs (saved z ctx (recAt p xs)) ctx (recAt p xs) (ctx+240)
      e a.exec a.risk (location a v) tail visits page)
    (miss : RiskWire.lookup tail page = none) :
    ¬ Valid e a v tail := by
  rintro ⟨_,k,r,eq,hit,_⟩
  have same := Option.some.inj (eq.symm.trans (TickOldCell.key visit))
  subst k
  rw [miss] at hit;contradiction

theorem present (visit : TickVisit.Inputs (saved z ctx (recAt p xs)) ctx (recAt p xs) (ctx+240)
      e a.exec a.risk (location a v) tail visits page)
    (hit : RiskWire.lookup tail page = some raw) :
    Valid e a v tail ↔ Matches a.exec (location a v) ∧
      TickOldCell.prior e a.exec a.risk (location a v) tail raw v.leg.q
        (Wire.read a.exec.data 100 8) := by
  constructor
  · rintro ⟨matchRec,k,r,eq,sel,prop⟩
    have same := Option.some.inj (eq.symm.trans (TickOldCell.key visit))
    subst k
    rw [hit] at sel
    cases sel
    exact ⟨matchRec,prop⟩
  · rintro ⟨hdr,cell⟩
    exact ⟨hdr,page,raw,TickOldCell.key visit,hit,cell⟩

theorem decision (input : Member u p xs ctx a v) (ok : Allowed a v) (live : Active a v)
    (made : make p xs ctx a u = .ok () z)
    (visit : TickVisit.Inputs (saved z ctx (recAt p xs)) ctx (recAt p xs) (ctx+240)
      e a.exec a.risk (location a v) tail visits page)
    (win : ∀ raw, RiskWire.lookup tail page = some raw → Window (saved z ctx (recAt p xs)) raw)
    (room : 336 ≤ u.stackSp.toNat) :
    FundSpec.Spec u (old p xs ctx) (Valid e a v tail) (fun y => Kept u y ctx 336) := by
  cases sel : RiskWire.lookup tail page with
  | none =>
    have refused : ∃ w, old p xs ctx u = .err (if _ : Matches a.exec (location a v) then 6022 else 6023) w := by
      by_cases yes : Matches a.exec (location a v)
      · rw [dite_eq_left yes];exact missing input ok live made yes visit sel
      · rw [dite_eq_right yes];exact ⟨z,mismatch input ok live made yes⟩
    obtain ⟨_,err⟩ := refused
    exact ⟨fun yes => (absent visit sel yes).elim,fun op => by rw [err] at op;contradiction⟩
  | some raw =>
    obtain ⟨sz,endAt⟩ := win raw sel
    obtain ⟨acc,y,_,_,keep,res⟩ := BankReleaseIndexed.indexed input ok live made visit sel sz endAt room
    constructor
    · intro valid
      obtain ⟨hdr,cell⟩ := (present visit sel).mp valid
      exact ⟨_,(res _).mpr ⟨hdr,cell,rfl⟩⟩
    · intro post op
      obtain ⟨hdr,cell,rfl⟩ := (res post).mp op
      exact ⟨(present visit sel).mpr ⟨hdr,cell⟩,keep⟩

end Program.BankReleasePrior
