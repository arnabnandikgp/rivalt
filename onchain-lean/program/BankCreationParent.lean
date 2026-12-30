import BankGenesisSigned
import CreateLayoutEntry
import BankFundReads

namespace Program.BankCreationParent
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open CreateLayout (payer cfg marketPtr dst system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}

open GovernLookup
variable {g q pid : Ptr}

theorem protocol (room : 72 ≤ s.stackSp.toNat)
    (ok : Create.protocolRecord g q pid s = .ok () t) :
    Checked s q pid 42 ∧ Frame s t 72 ∧ t.rent = s.rent := by
  have parts : Create.protocolRecord g q pid =
      (Govern.record q pid 42 0x288348732b65272d >>= fun _ =>
        protocolKey q pid >>= fun _ => requireKeyEq (AccountView.dataPtr q+10)
          (AccountView.keyPtr g)) := by
    simp only [protocolKey,GovernRole.assoc]
    rfl
  rw [parts] at ok
  simp only [bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff] at ok
  obtain ⟨v,head,_,look,_,rfl⟩ := ok
  obtain ⟨check,eq⟩ := BankObserved.header head
  subst v
  exact ⟨check,BankScratch.protocol room look,BankSetupRent.checkedKey (s := protocolArgs s q)
    (q := q) (pid := pid) (b := s.stackSp-72) (n := 2) (off := 40) look⟩

theorem market (room : 88 ≤ s.stackSp.toNat)
    (ok : Create.marketRecord q pid s = .ok () t) :
    Checked s q pid 83 ∧ Frame s t 88 ∧ t.rent = s.rent := by
  obtain ⟨a,f⟩ := BankFundReads.market room ok
  change (Govern.record q pid 83 0x9ac6e30037d5bedb >>= fun _ => marketKey q pid) s = _ at ok
  rw [bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨v,head,key⟩ := ok
  obtain ⟨_,eq⟩ := BankObserved.header head
  subst v
  exact ⟨a,f,BankSetupRent.checkedKey (s := marketArgs s q)
    (q := q) (pid := pid) (b := s.stackSp-88) (n := 3) (off := 56) key⟩

theorem data (bank : BankInput s p xs len e keys op) {k : Nat}
    (idx : i < xs.length) (v : Field xs i k (receiver s p xs len)) :
    Data xs i k := ⟨idx,v.width,bank.passive _ idx v.original v.owner⟩

theorem listed (bank : BankInput s p xs len e keys op) (tab : Table s p xs len)
    (idx : i < xs.length) (v : Field xs i 83 (receiver s p xs len))
    (f : Frame s t used) (room : 88 ≤ t.stackSp.toNat)
    (service : GovernCheck.Derives e (row s p xs i)
      [Creation.seed "market",field (row s p xs i) 42 4]
      (marketResult t (accPtr p xs i) (OwnerPair.program p xs len))) :
    CreateLayoutGuard.Market t (accPtr p xs i) (OwnerPair.program p xs len) e (row s p xs i) := by
  have pid := (BankLayout.instruction tab.wire tab.below).2.2
  rw [bank.id] at pid
  exact ⟨after (BankTable.image tab (data bank idx v)) f,keyAfter pid f,
    BankTable.size.trans v.width,room,service⟩

end Program.BankCreationParent
