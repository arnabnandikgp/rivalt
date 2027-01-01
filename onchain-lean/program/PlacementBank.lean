import PlacementFinancial
import BankTable

namespace Program.PlacementBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open AccountView (keyPtr dataPtr)

structure Slots where
  actor : Ptr
  dom : Ptr
  sig : Ptr
  market : Ptr
  status : Ptr
  risk : Ptr
  layout : Ptr
  ma : Ptr
  exec : Ptr
  order : Ptr
  pid : Ptr

structure Rows where
  actor : Raw
  dom : Raw
  sig : Raw
  market : Raw
  status : Raw
  risk : Raw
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
def signed (p : Slots) := domain p >>= fun _ => PlacementHeaders.signing p.dom p.sig p.pid
def listed (p : Slots) := signed p >>= fun _ => PlacementHeaders.listing p.dom p.market p.status p.pid
def priced (p : Slots) := listed p >>= fun _ => PlacementHeaders.snapshot p.dom p.market p.risk p.pid
def mapped (p : Slots) := priced p >>= fun _ => PlacementHeaders.layout p.dom p.market p.layout p.pid
def funded (p : Slots) := mapped p >>= fun _ => PlacementHeaders.financial p.dom p.ma p.exec p.pid
def fixed (p : Slots) := PlacementEntry.fixed p.actor p.dom p.sig p.market p.status p.risk p.layout
    p.ma p.exec p.order p.pid

theorem parts (p : Slots) : fixed p = (funded p >>= fun _ => finish p) := by
  simp only [funded,mapped,priced,listed,signed,domain,start,finish,GovernRole.assoc]
  rfl

structure Images (s : SvmState) (p : Slots) (e : Env) (y : Rows) : Prop where
  program : Address.Stored s p.pid e.runtime.clearing
  marker : s.mem p.actor = ABI.nonDupMarker
  signer : s.readU8 (p.actor+ABI.accIsSignerOffset) ≠ 0 ↔ y.actor.signer = true
  dom : Image s p.dom y.dom
  sig : Image s p.sig y.sig
  market : Image s p.market y.market
  status : Image s p.status y.status
  risk : Image s p.risk y.risk
  layout : Image s p.layout y.layout
  ma : Image s p.ma y.ma
  exec : Image s p.exec y.exec
  domSize : y.dom.data.length = 82
  sigSize : y.sig.data.length = 76
  marketSize : y.market.data.length = 83
  statusSize : y.status.data.length = 51
  riskSize : y.risk.data.length = 243
  layoutSize : y.layout.data.length = 64
  maSize : y.ma.data.length = 1698
  execSize : y.exec.data.length = 124
  order : OwnerAdmission.Meta s p.order y.order
  writable : s.readU8 (p.order+ABI.accIsWritableOffset) ≠ 0 ↔ y.order.account.writable = true
  high : s.stackSp.toNat ≤ (p.order+ABI.accIsWritableOffset).toNat
  room : 752 ≤ s.stackSp.toNat

/-- Service agreement at reached lookups only. An address may fail. -/
structure Responses (s : SvmState) (p : Slots) (e : Env) (y : Rows) : Prop where
  domainKey : Derives e y.dom [[100,111,109,97,105,110],field y.dom 10 2]
    (GovernLookup.domainResult s p.dom p.pid)
  signing : ∀ u, domain p s = .ok () u → Derives e y.sig (PlacementSigning.seeds y.dom)
    (PlacementSeed.result u 0x6e676973 (keyPtr p.dom) p.sig p.pid)
  market : ∀ u, signed p s = .ok () u →
    Derives e y.market [[109,97,114,107,101,116],field y.market 42 4]
      (GovernLookup.marketResult u p.market p.pid)
  state : ∀ u, signed p s = .ok () u → ∀ v, Create.marketRecord p.market p.pid u = .ok () v →
    Derives e y.status [[109,115,116,97,116,101],field y.market 42 4]
      (ObserveMarket.stateResult v p.market p.status p.pid)
  risk : ∀ u, listed p s = .ok () u → Derives e y.risk (GovernRisk.seeds y.dom y.market)
    (GovernLookup.riskResult u p.dom p.market p.risk p.pid)
  layout : ∀ u, priced p s = .ok () u → Derives e y.layout [Creation.seed "risk_layout",field y.layout 42 4]
    (RegisterLookup.layoutResult u p.layout p.pid)
  margin : ∀ u, mapped p s = .ok () u → Derives e y.ma (PlacementMargin.seeds y.ma)
    (RegisterLookup.userResult u p.ma p.pid)
  execution : ∀ u, mapped p s = .ok () u → ∀ v, PlacementMargin.check p.dom p.ma p.pid u = .ok () v →
    Derives e y.exec (PlacementExecutionRecord.seeds y.exec)
      (PlacementSeed.result v 0x63657865 (dataPtr p.exec+10) p.exec p.pid)

end Program.PlacementBank
