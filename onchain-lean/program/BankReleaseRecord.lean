import BankReleaseDirectory

namespace Program.BankReleaseRecord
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

theorem bytes (r : Raw) (i n : Nat) (bound : i+n ≤ r.data.length) :
    encode n (Wire.read r.data i n) = field r i n ∧ Wire.read r.data i n < 256^n := by
  have size : (field r i n).length = n := by
    simp only [field,List.length_take,List.length_drop]
    omega
  have found := Output.recover (field r i n)
  rw [size] at found
  exact found.symm

theorem one (r : Raw) (i : Nat) (bound : i+1 ≤ r.data.length) :
    field r i 1 = [byte r i] := (bytes r i 1 bound).1.symm

theorem eight (r : Raw) (i : Nat) (bound : i+8 ≤ r.data.length) :
    field r i 8 = encode 8 (word r i).toNat ∧ (word r i).toNat = Wire.read r.data i 8 := by
  obtain ⟨yes,hi⟩ := bytes r i 8 bound
  have same : (word r i).toNat = Wire.read r.data i 8 := Nat.mod_eq_of_lt hi
  exact ⟨by rw [same,yes],same⟩

theorem pieces (r : Raw) :
    field r 81 27 = field r 81 1 ++ (field r 82 1 ++ (field r 83 8 ++
      (field r 91 1 ++ (field r 92 8 ++ field r 100 8)))) := by
  rw [field,show 27 = 1+(1+(8+(1+(8+8)))) from rfl]
  repeat rw [List.take_add,List.drop_drop]
  rfl

theorem record (r : Raw) (size : r.data.length = 124) (tag : byte r 81 = 1)
    (matchRec : Matches r loc) :
    0 < TickRule.generation r ∧ field r 81 27 = Venue.Tick.location loc (TickRule.generation r) := by
  obtain ⟨side,page,off,valid,gen⟩ := matchRec
  have last := eight r 100 (by omega)
  have positive : 0 < (word r 100).toNat := UInt64.lt_iff_toNat_lt.mp gen
  have fits : (loc.page % 2^64).toNat < 2^64 := by omega
  have id : (word r 83).toNat = (loc.page % 2^64).toNat := by rw [page];exact Nat.mod_eq_of_lt fits
  rw [TickRule.generation,← last.2,pieces,one r 81 (by omega),one r 82 (by omega),
    (eight r 83 (by omega)).1,one r 91 (by omega),(eight r 92 (by omega)).1,last.1,
    tag,side,id,off,valid,TickLocationImage.location,locationBytes]
  refine ⟨positive,?_⟩
  simp only [List.append_assoc]
  rfl

theorem applyOrders {r l : Raw} {x y : Venue.Tick.Member} {pending : Bool}
    (m : TickRule.Metadata l r x y pending) (eq : pending = false) :
    TickRule.Metadata l r x y false := eq ▸ m

variable (h : BankReleaseCollection.Service s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
    (live : Active (rows s p xs) v)
include h start live

theorem indexed (oldRaw raw : Raw) :
    let a := rows s p xs
    TickRule.Indexed a.risk a.exec (originSite s p xs e addr keys v left oldRaw)
      (destinationSite s p xs e addr keys v left raw) (word a.risk 56) := by
  intro a
  have link := (BankReleaseReady.metadata (addr := addr) (left := left)
    start.ready start.pass.allowed).1
  have data := BankReleaseSnapshot.input h.toPrevious start.ready start.pass
  have tag : byte a.exec 81 = 1 := start.pass.allowed.2.2.1.symm.trans ((TickMemberTag.indexed ..).mpr live)
  obtain ⟨gen,eq⟩ := record a.exec data.size tag (start.pass.indexed live).1
  have size : a.risk.data.length = 64 := BankTable.size.trans start.ready.2.2.2.1.risk.width
  have current : (stride a).toNat = Wire.read a.risk.data 46 8 := data.value
  have ord : (planAt s p xs e addr v left).orders = false := live.1
  have cleared := applyOrders link ord
  have bound : ValidWidth a := h.width start.ready
  have frac : (word a.pos 149).toNat = Wire.read a.pos.data 149 8 :=
    (eight a.pos 149 (by
      have ps : a.pos.data.length = 157 :=
        BankTable.size.trans start.ready.2.2.2.1.position.width
      omega)).2
  refine ⟨cleared,live.2,by rw [← current];exact bound,?_,?_,gen,eq,(eight a.risk 56 (by omega)).2.symm⟩
  · change Venue.Tick.atTick (Venue.Tick.contribution v.leg (word a.pos 45).toNat
      (Wire.read a.pos.data 149 8)) (Wire.read a.risk.data 46 8) = location a v
    rw [← current,← frac];rfl
  · change Venue.Tick.atTick (planAt s p xs e addr v left).y (Wire.read a.risk.data 46 8) =
      Venue.Tick.atTick (planAt s p xs e addr v left).y (stride a).toNat
    exact congrArg _ current.symm

end Program.BankReleaseRecord
