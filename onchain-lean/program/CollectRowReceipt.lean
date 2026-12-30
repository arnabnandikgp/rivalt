import CollectCarry

namespace Program.CollectRowReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput CollectTable CollectView CollectVisit Portfolio CollectShardCheck CollectCharge CollectDistribution
open CollectApply CollectLogFrame CollectProgress CollectSerialized WideMemory FundBuffer CollectCarry CollectShard CollectShardHost

/-! Joint acceptance of a positive-debt position. The address and
layout premises refer to the incoming table, never to a successful
credit, event or payment outcome. -/
structure Inputs (s : SvmState) (ctx a r l : Ptr) (e : Env) (domain account : Key)
    (st : Cross.Stage) (keys : RiskWire.Keys) (used : List Key) (i : Nat)
    (x : Row) (total prior : Nat) (f : Custody.State) : Prop where
  before : Before s ctx a r l st.margin i account x total prior f
  view : View s ctx st.remaining used
  links : Links s ctx (slot a i) e domain x.market
  address : Derived s ctx (slot a i) keys.settlement
  market : x.market = RiskWire.marketAt st.margin i
  leg : x.leg = RiskWire.readLeg st.margin i
  size : ∀ pool, RiskWire.lookup st.remaining keys.settlement = some pool → pool.data.length = 88
  /-- Order applies to the actual selected buffer. Equal bytes elsewhere
      in the input do not identify an account's serialized location. -/
  order : ∀ pool, RiskWire.lookup st.remaining keys.settlement = some pool →
    ∀ dest t, Collect.shard ctx (slot a i) s = .ok dest t → l.toNat+68 ≤ dest.toNat

variable {s t : SvmState} {ctx a r l acc seq : Ptr} {st : Cross.Stage} {keys : RiskWire.Keys}
    {pool : Raw} {i : Nat} {e : Env} {used : List Key} {domain account : Key} {x : Row}
    {total prior : Nat} {f : Custody.State}

theorem incoming (h : Inputs s ctx a r l e domain account st keys used i x total prior f)
    (sel : RiskWire.lookup st.remaining keys.settlement = some pool)
    (found : Collect.shard ctx (slot a i) s = .ok (AccountView.dataPtr acc) t) :
    l.toNat+68 ≤ (AccountView.dataPtr acc).toNat :=
  h.order pool sel _ t found

theorem posted (h : Inputs s ctx a r l e domain account st keys used i x total prior f)
    (sel : RiskWire.lookup st.remaining keys.settlement = some pool)
    (valid : Valid e pool domain x.market) (fit : CollectShardHost.Fits pool (paymentAt total prior x) seq) :
    ∃ acc t y, Collect.applyRow ctx (slot a i) r l s = .ok () y ∧
      Image (input t) acc pool ∧ View t ctx st.remaining (keys.settlement :: used) ∧
      Effect s t ctx 104 ∧
      Collect.shard ctx (slot a i) s = .ok (AccountView.dataPtr acc) t ∧
      Applied t y ctx a r l (AccountView.dataPtr acc) seq st.margin i domain account x total prior f := by
  have b := h.before
  have space := b.space
  have size := h.size pool sel
  obtain ⟨acc,t,im,next,fr,ok⟩ := selected h.view h.links (by omega) h.address sel size
  have yes := (ok _ _).mpr ⟨valid,rfl,rfl⟩
  have order := incoming h sel yes
  have pos := position b fr im size valid order
  have bound := pos.layout.fits
  obtain ⟨margin,cell,quote,_⟩ := CollectCarry.move b fr (by omega)
  have positive : 0 < value s (r+48) := by rw [b.quote.due];exact b.quote.pos
  obtain ⟨y,op,out⟩ := charged yes pos margin cell quote h.market h.leg positive
    ((compatible im size).mp fit)
  exact ⟨acc,t,y,op,im,next,fr,yes,out⟩

theorem necessary (h : Inputs s ctx a r l e domain account st keys used i x total prior f)
    (op : Collect.applyRow ctx (slot a i) r l s = .ok () t) :
    ∃ pool seq, RiskWire.lookup st.remaining keys.settlement = some pool ∧
      Valid e pool domain x.market ∧ CollectShardHost.Fits pool (paymentAt total prior x) seq := by
  have b := h.before
  have space := b.space
  have positive : 0 < value s (r+48) := by rw [b.quote.due];exact b.quote.pos
  rw [CollectCopy.pay positive,bind_ok_iff] at op
  obtain ⟨_,v,credit,_⟩ := op
  have op := credit
  rw [CollectPayment.split,bind_ok_iff] at op
  obtain ⟨p,u,lookup,_⟩ := op
  obtain ⟨pool,sel,valid⟩ := (decision h.view h.links (by omega) h.address h.size).mp ⟨p,u,lookup⟩
  have size := h.size pool sel
  obtain ⟨acc,w,im,_,fr,ok⟩ := selected h.view h.links (by omega) h.address sel size
  have order := incoming h sel ((ok _ _).mpr ⟨valid,rfl,rfl⟩)
  have pos := position b fr im size valid order
  have bound := pos.layout.fits
  obtain ⟨_,_,quote,_⟩ := CollectCarry.move b fr (by omega)
  have yes := (ok _ _).mpr ⟨valid,rfl,rfl⟩
  by_cases good : ∃ seq, CollectShardHost.Fits pool (paymentAt total prior x) seq
  · obtain ⟨seq,fit⟩ := good
    exact ⟨pool,seq,sel,valid,fit⟩
  obtain ⟨_,no,_⟩ := CollectCredit.refused yes pos.layout quote
    (fun ⟨seq,valid⟩ => good ⟨seq,(compatible im size).mpr valid⟩)
  rw [no] at credit
  contradiction

theorem agrees (h : Inputs s ctx a r l e domain account st keys used i x total prior f) :
    (∃ y, Collect.applyRow ctx (slot a i) r l s = .ok () y) ↔
      ∃ out, Cross.credit e.runtime domain account st keys x (paymentAt total prior x) = some out := by
  have pos : 0 < (paymentAt total prior x).pool := by
    have := h.before.quote.pos
    change 0 < due x
    omega
  rw [CollectShardHost.accepted pos]
  constructor
  · rintro ⟨_,ok⟩
    exact necessary h ok
  · rintro ⟨pool,seq,sel,valid,fit⟩
    obtain ⟨_,_,y,ok,_⟩ := posted h sel valid fit
    exact ⟨y,ok⟩

end Program.CollectRowReceipt
