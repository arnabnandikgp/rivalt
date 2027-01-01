import MarketReservesAccount
import JournalOpenAddress

namespace Program.MarketReservesParents
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle Bumps)
open MarketReservesWire (Slots slots)
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (asBytes)
variable {s t u v w : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {b : Bundle}
    {rt : StartRule.Runtime} {rest : List Row} {q : Slots} {k : Bumps}
open MarketReservesAccount (Inputs)
open MarketReservesRule (header parents mid)
open GovernLookup (protocolResult domainResult marketResult)
open JournalOpenRule (tied config domain market)
open JournalOpenAddress (configSpec domainSpec marketSpec)
open GovernCheck (Spec combine asSpec)
open Governance (field)

structure Responses (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) : Prop where
  cfg : protocolResult s q.cfg q.pid = rt.env.derive (config b.cfg.raw)
  dom : ∀ t, FirmEnroll.protocol q.g q.cfg q.pid s = .ok () t →
    domainResult t q.domain q.pid = rt.env.derive (domain b.domain.raw)
  marketKey : ∀ t u, FirmEnroll.protocol q.g q.cfg q.pid s = .ok () t →
    ProducerEnroll.domain q.domain q.pid t = .ok () u →
    marketResult u q.market q.pid = rt.env.derive (market b.market.raw)

def run (q : Slots) :=
  MarketReserves.parents q.g q.cfg q.domain q.market q.mint q.pid

def mint (q : Slots) :=
  requireKeyEq (dataPtr q.domain+12) (keyPtr q.mint) 6003

theorem parts (q : Slots) :
    run q = (do
      FirmEnroll.protocol q.g q.cfg q.pid
      ProducerEnroll.domain q.domain q.pid
      JournalOpen.market q.domain q.market q.pid
      mint q) := by
  simp only [run,MarketReserves.parents,FeeOpen.address,JournalOpen.market,GovernRole.assoc]
  rfl

theorem checked (im : Inputs s q b) (head : header rt b)
    (service : Responses s q rt b) (room : 248 ≤ s.stackSp.toNat) :
    Spec s (run q s) 248 (parents rt b) := by
  have cfg := configSpec (pid:=q.pid) (b:=b.g) im.payer im.cfg head.2.2.1.2.2.1 (by omega)
  rw [service.cfg] at cfg
  rw [parts]
  refine GovernCheck.change (P:=
    (rt.env.derive (config b.cfg.raw) = some b.cfg.raw.account.key ∧ tied b.cfg b.g) ∧
    (rt.env.derive (domain b.domain.raw) = some b.domain.raw.account.key ∧ byte b.domain.raw 8 = 7) ∧
    (rt.env.derive (market b.market.raw) = some b.market.raw.account.key ∧ tied b.market b.domain) ∧
    key b.domain.raw 12 = b.mint.raw.account.key) ?_ ?_
  · refine combine (b:=176) cfg ?_
    intro t c fc
    have level := fc.level
    have a := im.later fc
    have wide := head.2.2.2.1.2.2.1
    have dom := domainSpec (pid:=q.pid) a.dom wide (by omega)
    rw [service.dom t c] at dom
    refine combine (b:=88) dom ?_
    intro u d fd
    have ld := fd.level
    have p := a.later fd
    have mkt := marketSpec (pid:=q.pid) (b:=b.domain) p.dom.key p.market head.2.2.2.2.1.2.2.1 (by omega)
    rw [service.marketKey t u c d] at mkt
    refine combine (b:=0) mkt ?_
    intro v _ fm
    have src := p.later fm
    have denomination : AccountImage.KeyAt v (dataPtr q.domain+12) (key b.domain.raw 12) :=
      AccountImage.asKey src.dom.bytes 12 (by omega)
    apply asSpec
    intro w
    rw [mint,requireKeyEq_ok_iff,AccountImage.keyEq denomination src.mint.bytes.data]
  · simp only [tied,parents,and_assoc]
    rfl

end Program.MarketReservesParents
