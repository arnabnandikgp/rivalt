import CancelGate
import PlacementFinancial
import BankTable

namespace Program.CancelGateBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open AccountView (keyPtr dataPtr)

structure Slots where
  actor : Ptr
  dom : Ptr
  market : Ptr
  layout : Ptr
  ma : Ptr
  exec : Ptr
  order : Ptr
  pid : Ptr

structure Rows where
  actor : Raw
  dom : Raw
  market : Raw
  layout : Raw
  ma : Raw
  exec : Raw
  order : Raw

def start (p : Slots) : SolanaM Unit := do
  requireNonDup p.actor
  requireSigner p.actor

def finish (p : Slots) : SolanaM Unit := do
  requireNonDup p.order 2040
  requireWritable p.order

def domain (p : Slots) := start p >>= fun _ => Create.domainRecord p.dom p.pid
def listed (p : Slots) := domain p >>= fun _ => CancelGate.listing p.dom p.market p.pid
def mapped (p : Slots) := listed p >>= fun _ => PlacementHeaders.layout p.dom p.market p.layout p.pid
def funded (p : Slots) := mapped p >>= fun _ => PlacementHeaders.financial p.dom p.ma p.exec p.pid
def fixed (p : Slots) := CancelGate.fixed p.actor p.dom p.market p.layout p.ma p.exec p.order p.pid

theorem parts (p : Slots) : fixed p = (funded p >>= fun _ => finish p) := by
  simp only [funded,mapped,listed,domain,start,finish,GovernRole.assoc]
  rfl

structure Images (s : SvmState) (p : Slots) (e : Env) (y : Rows) : Prop where
  program : Address.Stored s p.pid e.runtime.clearing
  marker : s.mem p.actor = ABI.nonDupMarker
  signer : s.readU8 (p.actor+ABI.accIsSignerOffset) ≠ 0 ↔ y.actor.signer = true
  dom : Image s p.dom y.dom
  market : Image s p.market y.market
  layout : Image s p.layout y.layout
  ma : Image s p.ma y.ma
  exec : Image s p.exec y.exec
  domSize : y.dom.data.length = 82
  marketSize : y.market.data.length = 83
  layoutSize : y.layout.data.length = 64
  maSize : y.ma.data.length = 1698
  execSize : y.exec.data.length = 124
  order : OwnerAdmission.Meta s p.order y.order
  writable : s.readU8 (p.order+ABI.accIsWritableOffset) ≠ 0 ↔ y.order.account.writable = true
  high : s.stackSp.toNat ≤ (p.order+ABI.accIsWritableOffset).toNat
  room : 464 ≤ s.stackSp.toNat

/-- Service agreement at reached lookups only. An address may fail. -/
structure Responses (s : SvmState) (p : Slots) (e : Env) (y : Rows) : Prop where
  domainKey : Derives e y.dom [[100,111,109,97,105,110],field y.dom 10 2]
    (GovernLookup.domainResult s p.dom p.pid)
  market : ∀ u, domain p s = .ok () u →
    Derives e y.market [[109,97,114,107,101,116],field y.market 42 4]
      (GovernLookup.marketResult u p.market p.pid)
  layout : ∀ u, listed p s = .ok () u → Derives e y.layout [Creation.seed "risk_layout",field y.layout 42 4]
    (RegisterLookup.layoutResult u p.layout p.pid)
  margin : ∀ u, mapped p s = .ok () u → Derives e y.ma (PlacementMargin.seeds y.ma)
    (RegisterLookup.userResult u p.ma p.pid)
  execution : ∀ u, mapped p s = .ok () u → ∀ v, PlacementMargin.check p.dom p.ma p.pid u = .ok () v →
    Derives e y.exec (PlacementExecutionRecord.seeds y.exec)
      (PlacementSeed.result v 0x63657865 (dataPtr p.exec+10) p.exec p.pid)

end Program.CancelGateBank
