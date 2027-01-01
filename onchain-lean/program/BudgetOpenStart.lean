import BudgetOpenRead
import ProducerDomain
import LaneStartMarket

namespace Program.BudgetOpenStart
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (dataPtr keyPtr)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}

open BudgetOpenRule
variable {f : Fixed}

open BudgetOpenHeader (Slots Images)
variable {q : Slots}

open GovernInput (keyAfter)
open BankSetupMap (Call)

open BudgetOpenRead (Parent Layout)
open GovernCheck (Spec combine asSpec)
open GovernLookup (protocolResult marketResult)

variable {k : Key} {m : Ptr} {a b : Row}

theorem fields (who : Address.Stored s (keyPtr m) b.raw.account.key)
    (im : Parent s p a) (wide : 42 ≤ a.raw.data.length) (t : SvmState) :
    FirmEnrollProtocol.check m p s = .ok () t ↔ tied a b ∧ t = s := by
  have stored : AccountImage.KeyAt s (dataPtr p+10) (key a.raw 10) :=
    AccountImage.asKey im.bytes 10 (by omega)
  have ver : s.mem (dataPtr p+8) = byte a.raw 8 := AccountImage.asByte im.bytes 8 (by omega)
  simp [FirmEnrollProtocol.check,tied,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
    require_ok_iff,MakerDynamic.data,MakerDynamic.name,AccountImage.keyEq stored who.bytes.data,and_assoc]
  grind

theorem configSpec (who : Address.Stored s (keyPtr m) b.raw.account.key) (im : Parent s p a)
    (wide : 42 ≤ a.raw.data.length) (room : 72 ≤ s.stackSp.toNat) :
    Spec s (FirmEnroll.protocol m p pid s) 72 (protocolResult s p pid = some a.raw.account.key ∧
      tied a b) := by
  rw [FirmEnrollProtocol.parts]
  exact combine (FirmEnrollProtocol.derived im.key room) fun _ _ f =>
    asSpec (fields (b:=b) (keyAfter who f) (im.later f) wide)

def marketCheck (p pid : Ptr) : SolanaM Unit := do
  BudgetOpen.address p pid
  SolanaM.require ((← loadU8 (dataPtr p) 8) == 7) 6004

theorem marketSpec (im : Parent s p a) (wide : 83 ≤ a.raw.data.length)
    (room : 88 ≤ s.stackSp.toNat) :
    Spec s (marketCheck p pid s) 88 (marketResult s p pid = some a.raw.account.key ∧
      byte a.raw 8 = 7) := by
  have same : BudgetOpen.address p pid = LaneStartMarket.marketKey p pid := by
    simp only [LaneStartMarket.marketKey,MakerAddress.verify]
    rfl
  rw [marketCheck,same]
  refine combine (b:=0) (LaneStartMarket.derived im.key room) ?_
  intro u _ fr
  apply asSpec
  intro v
  have ver : u.mem (dataPtr p+8) = byte a.raw 8 :=
    AccountImage.asByte (im.later fr).bytes 8 (by omega)
  simp [bind_ok_iff,require_ok_iff,ver]
  grind

def run (q : Slots) := BudgetOpen.parents q.g q.c q.m q.pid

structure Responses (s : SvmState) (q : Slots) (rt : Runtime) (f : Fixed) : Prop where
  configKey : protocolResult s q.c q.pid = rt.env.derive (config f.cfg.raw)
  marketKey : ∀ t, FirmEnroll.protocol q.g q.c q.pid s = .ok () t →
    marketResult t q.m q.pid = rt.env.derive (market f.market.raw)

structure Parents (s : SvmState) (q : Slots) (f : Fixed) : Prop where
  cfg : Parent s q.c f.cfg
  market : Parent s q.m f.market

theorem prepared (h : Images s q rt f) (layout : Layout q f)
    (call : Call s t q.g q.y 76) : Parents t q f :=
  ⟨BudgetOpenRead.parent h.cfg layout.cfg call,BudgetOpenRead.parent h.market layout.market call⟩

theorem checked (im : Parents s q f) (head : header rt f)
    (payer : Address.Stored s (keyPtr q.g) f.gov.raw.account.key)
    (service : Responses s q rt f) (room : 160 ≤ s.stackSp.toNat) :
    Spec s (run q s) 160 (parents rt f) := by
  have cfg := configSpec (pid:=q.pid) (b:=f.gov) payer im.cfg head.2.2.1.2.1 (by omega)
  rw [service.configKey] at cfg
  change Spec s ((FirmEnroll.protocol q.g q.c q.pid >>= fun _ => marketCheck q.m q.pid) s)
    160 (parents rt f)
  refine combine (b:=88) cfg ?_
  intro t c fc
  have level := fc.level
  have mkt := marketSpec (pid:=q.pid) (im.market.later fc) head.2.2.2.1.2.1 (by omega)
  rw [service.marketKey t c] at mkt
  exact mkt

end Program.BudgetOpenStart
