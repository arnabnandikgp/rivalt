import BankReleaseRisk

namespace Program.BankReleaseTable
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open GovernCheck BankReleaseWire
variable {e : Governance.Env} {b : ReleaseRoute.Slots}

structure Accounts where
  owner : Raw
  domain : Raw
  margin : Raw
  pos : Raw
  risk : Raw
  exec : Raw
  ledger : Raw

def rows (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Accounts :=
  let a := BankTable.record s p xs
  ⟨a 0,a 1,a 2,a 3,a 4,a 5,a 6⟩

structure Images (s : SvmState) (b : ReleaseRoute.Slots) (e : Governance.Env) (a : Accounts) : Prop where
  id : Address.Stored s b.pid e.runtime.clearing
  owner : OwnerAdmission.Meta s b.owner a.owner
  signer : s.readU8 (b.owner+ABI.accIsSignerOffset) ≠ 0 ↔ a.owner.signer
  domain : Image s b.d a.domain
  margin : Image s b.margin a.margin
  pos : Image s b.pos a.pos
  risk : Image s b.layout a.risk
  exec : Image s b.record a.exec
  ledger : Image s b.ledger a.ledger
  ds : a.domain.data.length = 82
  ms : a.margin.data.length = 1698
  ps : a.pos.data.length = 157
  rs : a.risk.data.length = 64
  es : a.exec.data.length = 124
  ls : a.ledger.data.length = 76

def Passive (xs : List SerializedAccSpec) := ∀ j, 1 ≤ j → j < 7 → (descriptor xs j).isExecutable = 0

theorem images (h : BankObserved.Input s p xs len) (id : BankWire.program s p xs len = e.runtime.clearing)
    (cnt : 7 ≤ xs.length) (sh : BankReleaseShape.Shape xs (receiver s p xs len)) (data : Passive xs) :
    Images s (layout p xs len) e (rows s p xs) := by
  have pid := (BankLayout.instruction h.wire h.low).2.2
  rw [id] at pid
  have slot (j : Nat) (lt : j < 7) :
      BankSlot.Slot s (accPtr p xs j) (BankTable.record s p xs j) (descriptor xs j).lamports :=
    (BankSlot.setup h.wire h.low (BankTable.member (by omega)) (BankReleaseShape.originals sh j lt)).1
  have im (j : Nat) (lo : 1 ≤ j) (lt : j < 7) :
      Image s (accPtr p xs j) (BankTable.record s p xs j) :=
    (slot j lt).image h.low (by
      change ((descriptor xs j).isExecutable != 0) = false
      rw [data _ lo lt];rfl)
  exact ⟨pid,(slot 0 (by decide)).info,(slot 0 (by decide)).signer,
    im 1 (by decide) (by decide),im 2 (by decide) (by decide),im 3 (by decide) (by decide),
    im 4 (by decide) (by decide),im 5 (by decide) (by decide),im 6 (by decide) (by decide),
    BankTable.size.trans sh.domain.width,BankTable.size.trans sh.margin.width,
    BankTable.size.trans sh.position.width,BankTable.size.trans sh.risk.width,
    BankTable.size.trans sh.record.width,BankTable.size.trans sh.ledger.width⟩

structure Answers (s : SvmState) (b : ReleaseRoute.Slots) (e : Governance.Env) (a : Accounts) : Prop where
  domain : Derives e a.domain [Creation.seed "domain",field a.domain 10 2]
    (GovernLookup.domainResult s b.d b.pid)
  margin : ∀ t, Create.domainRecord b.d b.pid s = .ok () t →
    key a.margin 42 = a.owner.account.key → Derives e a.margin (BankReleaseMargin.seeds a.margin)
      (Address.margin t b.owner b.margin b.pid)
  pos : ∀ t, Create.domainRecord b.d b.pid s = .ok () t →
    ∀ u, Owner.requireMargin b.owner b.margin b.pid 6006 t = .ok () u →
    Derives e a.pos (BankReleasePosition.seeds a.margin a.pos) (OwnerPosition.key u b.margin b.pos b.pid)
  records : ∀ t, Create.domainRecord b.d b.pid s = .ok () t →
    ∀ u, Owner.requireMargin b.owner b.margin b.pid 6006 t = .ok () u →
    ∀ v, Owner.requirePosition b.margin b.pos b.pid u = .ok () v →
    Derives e a.risk [Creation.seed "risk_layout",field a.risk 42 4]
      (RegisterLookup.layoutResult v b.layout b.pid) ∧
    (∀ w, Register.layout b.layout b.pid v = .ok () w →
      Derives e a.exec (BankReleaseExec.seeds a.pos) (BankReleaseExec.response w b.pos b.record b.pid)) ∧
    (∀ w, Release.records b.pos b.layout b.record b.d b.pid v = .ok () w →
      Wire.read a.ledger.data 42 2 = 0 → Derives e a.ledger (BankReleaseLedger.seeds a.domain)
        (CashLedgerGate.answer w b.ledger b.d b.pid))

end Program.BankReleaseTable
