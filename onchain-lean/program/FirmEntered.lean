import FirmTime

namespace Program.FirmEntered
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {actor book out : Raw} {msg : Bytes} {move : Bool}
    {xs : List SerializedAccSpec} {keys : Nat → Key}
open FirmRule
variable {e : FirmRule.Env}
open FirmRoute
open BankWire
open MakerWire (row)
open BankTable (descriptor)
open FirmBank
variable (h : Context s p xs len e keys)

abbrev arg (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) := BankWire.message s p xs len
abbrev acct (p : Ptr) (xs : List SerializedAccSpec) := data (accPtr p xs 1)

def Ready (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (move : Bool) :=
  current e (row s p xs 0) (row s p xs 1) (arg s p xs len) move = true ∧
    room (row s p xs 1) move = true

def Accept (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) (move : Bool) :=
  xs.length = 2 ∧ BankAlias.Distinct keys xs.length ∧
    Prepared s p xs len e move ∧ Ready s p xs len e move

include h

theorem decision :
    Accept s p xs len e keys move ↔ xs.length = 2 ∧ BankOriginal.Unique xs ∧
      Prepared s p xs len e move ∧ Ready s p xs len e move := by
  rw [Accept,BankAlias.distinct h.serial]

theorem inputs (ok : gate p len xs move s = .ok () t) :
    FirmRun.Inputs t (name (accPtr p xs 0)) (acct p xs) (OwnerPair.message p xs)
      (row s p xs 0) (row s p xs 1) (arg s p xs len) move ∧ FirmTime.Clock t e := by
  obtain ⟨two,orig,prepared,fr⟩ := entered h ok
  have tab := table h orig
  have who := BankTable.slot (i := 0) tab (by omega)
  have ma := BankTable.slot (i := 1) tab (by omega)
  have above := Nat.le_trans h.input.low ma.high
  obtain ⟨hi,im,_⟩ := BankLayout.instruction h.input.wire h.input.low
  have level := fr.level
  have room := h.room
  have align := h.align
  have low := h.input.low
  have tr := fr.trace
  simp only [traceOf,Prod.mk.injEq] at tr
  exact ⟨⟨keyAfter who.info.address fr,OwnerScratch.keepInput ma.data above (below fr),
    Nat.le_trans (by omega) above,FirmRule.size prepared.1,
    OwnerScratch.keepInput im hi (below fr),Nat.le_trans (by omega) hi,
    by rw [arg,message,BankWire.length];exact prepared.2⟩,
    by omega,by omega,by omega,tr.2.1.trans h.slot,by rw [tr.1,h.time]⟩

theorem run (tag : Select s p len xs move) (ok : gate p len xs move s = .ok () t) :
    FirmChange.entry p s = FirmRun.result (FirmTime.base t move) (acct p xs) e
      (row s p xs 0) (row s p xs 1) (arg s p xs len) move ∧
    Frame s (FirmTime.base t move) (88+FirmTime.used move) := by
  obtain ⟨two,_,_,fr⟩ := entered h ok
  obtain ⟨im,clock⟩ := inputs h ok
  obtain ⟨done,frame⟩ := FirmTime.step im clock
  rw [dispatch h.input.wire h.input.low (by omega) tag,MakerClock.bind ok]
  exact ⟨done,compose fr frame⟩

end Program.FirmEntered
