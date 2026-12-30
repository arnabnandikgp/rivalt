import LaneStartBindings

namespace Program.LaneStartAuthority
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open LaneStartWire
open LaneEndAuthority (RegOK BudgetOK env)
open MakerExitRequest (registrationSeeds marginSeeds)
open LaneEndWire (budgetSeeds)
variable {s t u : SvmState} {o r m k b pid prod code : Ptr}
    {owner reg ma market budget producer programData : Raw} {e : FirmRule.Env}

open LaneStartBindings
open MakerExitLookup (regResult marginResult)
open LaneEndAddresses (budgetResult)

structure Context (s : SvmState) (o r m k b pid : Ptr) (e : FirmRule.Env)
    (owner reg ma market budget : Raw) : Prop where
  who : Address.Stored s (name o) owner.account.key
  registration : MakerHeader.Image s r reg
  root : MakerHeader.Image s m ma
  listed : MakerHeader.Image s k market
  cap : MakerHeader.Image s b budget
  program : Address.Stored s pid e.clearing
  mr : s.stackSp.toNat ≤ (m+ABI.accIsWritableOffset).toNat
  br : s.stackSp.toNat ≤ (b+ABI.accIsWritableOffset).toNat
  mw : s.readU8 (m+ABI.accIsWritableOffset) ≠ 0 ↔ ma.account.writable = true
  bw : s.readU8 (b+ABI.accIsWritableOffset) ≠ 0 ↔ budget.account.writable = true
  room : 392 ≤ s.stackSp.toNat
  ms : ma.data.length = 1698
  ks : market.data.length = 83
  bs : budget.data.length = 76
  rs : reg.data.length = 215
  regLookup : regResult s r pid = e.address (registrationSeeds reg)
  rootLookup : ∀ t, Frame s t 88 → marginResult t o r m pid = e.address (marginSeeds owner reg ma)
  marketLookup : ∀ t, Frame s t 192 → GovernLookup.marketResult t k pid = e.address (marketSeeds market)
  budgetLookup : ∀ t, Frame s t 280 → budgetResult t b k pid = e.address (budgetSeeds budget market)

variable (h : Context s o r m k b pid e owner reg ma market budget)
include h

theorem spec :
    Spec s (LaneStartAccess.identities o r m k b pid s) 392 (right e owner reg ma market budget) := by
  have room := h.room
  have regStep := LaneEndAuthority.regSpec (owner:=owner) (ma:=ma) (e:=e) h.who h.registration
    h.root.info.address h.program (by omega) (fun _ => h.regLookup)
  unfold LaneStartAccess.identities right
  refine combine (b:=304) regStep ?_
  intro t _ f
  have d1 := f.level
  have maStep := MakerExitBound.marginSpec (owner:=owner) (e:=env e)
    (keyAfter h.who f) (MakerHeader.later h.registration f) (MakerHeader.later h.root f)
    (keyAfter h.program f) (by rw [SvmState.readU8,f.keep _ h.mr];exact h.mw)
    (by omega) h.rs (fun _ => h.rootLookup t f)
  refine combine (b:=200) maStep ?_
  intro u _ g
  have fg := compose f g
  have d2 := fg.level
  refine combine (a:=0) (b:=200) (asSpec (rootMode (MakerHeader.later h.root fg) h.ms)) ?_
  intro v _ w
  have beforeMarket := compose fg w
  have d3 := beforeMarket.level
  have marketStep := LaneStartMarket.spec (e:=e) (MakerHeader.later h.listed beforeMarket)
    (MakerHeader.later h.root beforeMarket) h.ks h.ms (by omega) (h.marketLookup v beforeMarket)
  refine combine (b:=112) marketStep ?_
  intro z _ a
  have ready := compose beforeMarket a
  have d4 := ready.level
  have capacity := LaneEndAuthority.budgetSpec (e:=e) (lane:=market) (l:=k)
    (MakerHeader.later h.cap ready) (keyAfter h.program ready)
    (by rw [SvmState.readU8,ready.keep _ h.br];exact h.bw) (by omega) (fun _ => h.budgetLookup z ready)
  exact combine capacity (fun _ _ last => asSpec (marketLink (market:=market)
    (MakerHeader.later h.cap (compose ready last)) h.bs (keyAfter h.listed.info.address (compose ready last))))

end Program.LaneStartAuthority
