import BankReleasePrepare

namespace Program.BankReleaseMember
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseBoot BankReleaseSite
open BankReleasePrepare TickMemberRead
variable {ctx width n : Ptr} {e : Governance.Env} {addr : RiskWire.Keys}
    {v : Portfolio.Row} {a : Accounts} {b : ReleaseRoute.Slots} {z : SvmState}

abbrev recAt (p : Ptr) (xs : List SerializedAccSpec) := AccountView.dataPtr (accPtr p xs 5)
abbrev riskAt (p : Ptr) (xs : List SerializedAccSpec) := AccountView.dataPtr (accPtr p xs 4)
def stride (a : Accounts) := word a.risk 46
def ValidWidth (a : Accounts) := 0 < (stride a).toNat ∧ (stride a).toNat ≤ 1000000000000000

structure Member (u : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (ctx : Ptr)
    (a : Accounts) (v : Portfolio.Row) : Prop where
  inputs : TickBefore.Inputs u ctx (recAt p xs) (pp p xs) (riskAt p xs) (stride a) a.pos v
  recData : BytesAt u (recAt p xs) a.exec.data
  recSize : a.exec.data.length = 124
  width : (stride a).toNat = Wire.read a.risk.data 46 8

theorem checked (svc : Market s p xs len e keys addr) (ready : Ready s p xs len e keys)
    (prior : Prepared s t u p xs len ctx e addr v) (space : 1432 ≤ s.stackSp.toNat)
    (valid : ValidWidth (rows s p xs)) :
    Member u p xs ctx (rows s p xs) v := by
  have sh := ready.2.2.2.1
  have info := images svc.wire svc.id ready.1.1 sh (svc.passive sh)
  have dep := prior.initial.frame.level
  rw [prior.initial.level] at dep
  have level := prior.bank.level
  have pos := after info.pos prior.bank
  have layout := after info.risk prior.bank
  have recordView := after info.exec prior.bank
  have ps : s.stackSp.toNat ≤ (pp p xs).toNat := info.pos.above
  have rs : s.stackSp.toNat ≤ (recAt p xs).toNat := info.exec.above
  have cap : (recAt p xs).toNat+(rows s p xs).exec.data.length ≤ 2^64 := recordView.bytes.fits
  rw [info.es] at cap
  have fit : 46+8 ≤ (rows s p xs).risk.data.length := by rw [info.rs];decide
  refine ⟨⟨⟨pos.bytes,info.ps,BankReleaseRow.leg prior.loaded,prior.loaded.2,
    by split at level <;> omega,by omega,by omega⟩,
    OwnerRead.wordAt layout.bytes 46 fit,valid,by omega,cap⟩,recordView.bytes,info.es,?_⟩
  exact (congrArg UInt64.toNat (OwnerRead.wordAt layout.bytes 46 fit)).symm.trans
    (OwnerImage.read64 layout.bytes 46 fit)

def Current (a : Accounts) (v : Portfolio.Row) :=
  TickMemberTag.tag v.leg (orders a.pos) = byte a.exec 81 ∧
    (orders a.pos = true → Wire.read a.exec.data 92 16 = 0)

theorem current (h : Member u p xs ctx a v) :
    TickBefore.current u (recAt p xs) a.pos v ↔ Current a v := by
  have size := h.recSize
  have tag : u.readU8 (recAt p xs+81) = byte a.exec 81 := AccountImage.asByte h.recData 81 (by omega)
  have data : WideMemory.value u (recAt p xs+92) = Wire.read a.exec.data 92 16 :=
    WideMemory.read h.recData 92 (by omega)
  rw [TickBefore.current,tag,data];rfl

end Program.BankReleaseMember
