import BankCreationRent
import CreateList
import CreateDomainRoute

namespace Program.BankCreationTrial
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

/-- Return the bumps obtained before the handler runs. Unused positions are zero. -/
abbrev Bumps := UInt8 × UInt8 × UInt8 × UInt8

def trial (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (op : Op) : SolanaM Bumps :=
  let a := accPtr p xs
  let pid := OwnerPair.program p xs len
  let msg := OwnerPair.message p xs
  match op with
  | .protocol => do
    let b ← BankProtocolTrial.trial p xs len
    return (b,0,0,0)
  | .margin => do
    Create.fresh (a 0) (a 2) (a 3)
    let bs ← CreateMargin.setup (a 0) (a 2) pid msg
    Create.invoke (a 0) (a 2) (a 3) pid 1698 bs.1
    return (bs.2,0,0,0)
  | .isolated => do
    Create.fresh (a 0) (a 3) (a 4)
    let bs ← CreateIso.setup (a 1) (a 2) (a 3) pid msg
    Create.invoke (a 0) (a 3) (a 4) pid 157 bs.1
    return (bs.2,0,0,0)
  | .layout => do
    Create.fresh (a 0) (a 3) (a 4)
    Create.protocolRecord (a 0) (a 1) pid
    Create.marketRecord (a 2) pid
    let bs ← CreateLayout.setup (a 2) (a 3) pid
    Create.invoke (a 0) (a 3) (a 4) pid 64 bs.1
    return (bs.2,0,0,0)
  | .signing => do
    Govern.authority (a 0) (a 1) (a 2) pid
    Create.fresh (a 0) (a 3) (a 4)
    let bs ← CreateSign.setup (a 2) (a 3) pid
    Create.invoke (a 0) (a 3) (a 4) pid 76 bs.1
    return (bs.2,0,0,0)
  | .grant => do
    Govern.authority (a 0) (a 1) (a 2) pid
    Create.fresh (a 0) (a 4) (a 5)
    CreateGrant.belongs (a 2) (a 3) pid
    let bs ← CreateGrant.setup (a 2) (a 3) (a 4) pid msg
    Create.invoke (a 0) (a 4) (a 5) pid 88 bs.1
    return (bs.2,0,0,0)
  | .listing => do
    Govern.authority (a 0) (a 1) (a 2) pid
    requireWritable (a 2)
    Create.fresh (a 0) (a 3) (a 5)
    Create.fresh (a 0) (a 4) (a 5)
    let bs ← CreateList.setup (a 3) pid msg
    Create.invoke (a 0) (a 3) (a 5) pid 83 bs.1
    storeU64 bs.1 145 0x65746174736d
    let sb ← Create.find (a 4) pid bs.1 2
    Create.invoke (a 0) (a 4) (a 5) pid 51 bs.1
    return (bs.2,sb,0,0)
  | .domain => do
    Create.protocolRecord (a 0) (a 1) pid
    let db ← Create.domainAccount (a 0) (a 3) (a 8) pid msg
    let ab ← Create.vaultAuthority (a 4) pid msg
    let vb ← Create.vaultAccount (a 0) (a 2) (a 4) (a 5) (a 7) (a 8) pid msg
    let lb ← Create.cashAccount (a 0) (a 6) (a 8) pid msg
    return (db,ab,vb,lb)

def finish (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (op : Op) (bs : Bumps) : SolanaM Unit :=
  let a := accPtr p xs
  let pid := OwnerPair.program p xs len
  let msg := OwnerPair.message p xs
  match op with
  | .protocol => BankProtocolTrial.finish p xs bs.1
  | .margin => CreateMargin.complete (a 0) (a 1) (a 2) pid msg bs.1
  | .isolated => CreateIso.complete (a 0) (a 1) (a 2) (a 3) pid msg bs.1
  | .layout => CreateLayout.complete (a 2) (a 3) msg bs.1
  | .signing => CreateSign.complete (a 2) (a 3) msg bs.1
  | .grant => CreateGrant.complete (a 2) (a 3) (a 4) msg bs.1
  | .listing => CreateList.complete (a 2) (a 3) (a 4) msg bs.1 bs.2.1
  | .domain =>
    CreateDomainRoute.complete ⟨a 0,a 1,a 2,a 3,a 4,a 5,a 6,a 7,a 8,pid,msg⟩
      bs.1 bs.2.1 bs.2.2.1 bs.2.2.2

def surplus (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (op : Op) : SolanaM Unit :=
  let a := accPtr p xs
  let n := UInt64.ofNat xs.length
  match op with
  | .protocol => CreateWire.stop (a 2) (n-3) len 8 1 0 0
  | .margin => CreateWire.stop (a 3) (n-4) len 13 2 0 0
  | .isolated => CreateWire.stop (a 4) (n-5) len 10 1 3 0
  | .layout => CreateWire.stop (a 4) (n-5) len 26 3 0 0
  | .signing => CreateWire.stop (a 4) (n-5) len 40 3 0 0
  | .grant => CreateWire.stop (a 5) (n-6) len 49 4 0 0
  | .listing => CreateWire.stop (a 5) (n-6) len 13 2 3 4
  | .domain => CreateWire.stop (a 8) (n-9) len 10 3 5 6

def run (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (op : Op) : SolanaM Unit := do
  let bs ← trial p xs len op
  if xs.length = BankCreateWire.count op ∧ BankCreateWire.width op ≤ len.toNat then
    finish p xs len op bs
  else
    surplus p xs len op

variable {op : Op}

theorem valid (fits : Fits xs len op) : run p xs len op = body p xs len op := by
  unfold Fits at fits
  cases op <;> simp only [run,ite_eq_left fits,trial,finish,body,
    CreateProtocol.parts,CreateProtocol.tail,BankProtocolTrial.trial,BankProtocolTrial.finish,
    CreateMargin.parts,CreateIso.parts,CreateLayout.parts,CreateSign.parts,CreateGrant.parts,
    CreateList.parts,CreateList.second,CreateDomainRoute.complete,CreateDomainGate.check,
    CreateDomainStore.saveDomain,CreateDomainStore.saveLedger,GovernRole.assoc,
    CreateInvoke.pureBind] <;> rfl

end Program.BankCreationTrial
