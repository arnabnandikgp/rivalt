import BankReleaseNewVisit

namespace Program.BankReleaseLanding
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

def Present (e : Governance.Env) (a : Accounts) (tail : List Raw) (dest : Venue.Tick.Location) :=
  ∃ page raw, Venue.Tick.pageKey e a.risk (Wire.read a.exec.data 79 2) dest = some page ∧
    RiskWire.lookup tail page = some raw ∧ TickHeader.accepts e raw a.risk
      (Wire.read a.exec.data 79 2) dest

structure Hit (mid dst : SvmState) (ctx : Ptr) (e : Governance.Env) (a : Accounts)
    (tail : List Raw) (addr : RiskWire.Keys) (priorKey : Key) (dest : Venue.Tick.Location)
    (page : Key) (raw : Raw) (acc : Ptr) : Prop where
  derived : Venue.Tick.pageKey e a.risk (Wire.read a.exec.data 79 2) dest = some page
  selected : RiskWire.lookup tail page = some raw
  header : TickHeader.accepts e raw a.risk (Wire.read a.exec.data 79 2) dest
  bytes : GovernInput.Image (CollectTable.input dst) acc raw
  view : CollectView.View dst ctx tail [page,priorKey,addr.risk,addr.state]
  effect : CollectView.Effect mid dst ctx 128

variable (visit : Next mid p xs ctx e a tail addr priorKey page dest)
    (window : ∀ raw, RiskWire.lookup tail page = some raw → Window mid raw)
include visit window

theorem accepted (op : Tick.page ctx (recAt p xs) (ctx+328) mid = .ok ptr dst) :
    ∃ raw acc, Hit mid dst ctx e a tail addr priorKey dest page raw acc ∧
      ptr = AccountView.dataPtr acc := by
  cases sel : RiskWire.lookup tail page with
  | none =>
    obtain ⟨_,missing,_⟩ := TickVisit.missing visit sel
    rw [missing] at op;contradiction
  | some raw =>
    obtain ⟨acc,state,im,tab,f,result⟩ := TickVisit.found visit sel
      (window _ sel).1 (window _ sel).2
    obtain ⟨hdr,ptrEq,rfl⟩ := (result _ _).mp op
    exact ⟨raw,acc,⟨BankReleaseNewVisit.key visit,sel,hdr,im,tab,f⟩,ptrEq⟩

theorem present (ok : Present e a tail dest) :
    ∃ raw, RiskWire.lookup tail page = some raw ∧ Window mid raw ∧
      TickHeader.accepts e raw a.risk (Wire.read a.exec.data 79 2) dest := by
  obtain ⟨k,raw,keyEq,sel,header⟩ := ok
  have eq := Option.some.inj (keyEq.symm.trans (BankReleaseNewVisit.key visit))
  subst k
  exact ⟨raw,sel,window _ sel,header⟩

theorem decision :
    (∃ ptr dst, Tick.page ctx (recAt p xs) (ctx+328) mid = .ok ptr dst) ↔
      Present e a tail dest := by
  constructor
  · rintro ⟨_,_,op⟩
    obtain ⟨raw,_,hit,_⟩ := accepted visit window op
    exact ⟨page,raw,hit.derived,hit.selected,hit.header⟩
  · intro ok
    obtain ⟨_,sel,win,hdr⟩ := present visit window ok
    obtain ⟨acc,dst,_,_,_,result⟩ := TickVisit.found visit sel win.1 win.2
    exact ⟨AccountView.dataPtr acc,dst,(result _ _).mpr ⟨hdr,rfl,rfl⟩⟩

end Program.BankReleaseLanding
