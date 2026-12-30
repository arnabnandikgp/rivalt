import CollectState

namespace Program.CollectRiskFind
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath
open CollectSequence
open CollectState

/-! Once the state is accepted, the risk lookup reuses the original
market key and preserves the first account and the caller's context. -/
variable {s t u v y : SvmState} {ctx p b d pid st a r : Ptr} {f : Found}
    {xs : List Raw} {used : List Key} {keys : RiskWire.Keys}
variable {record risk : Raw} {e : Env}

def second (s u : SvmState) (ctx p : Ptr) :=
  CollectArrange.args u p (s.readU64 (ctx+8)) (CollectMarket.buffer s)

theorem setup (v : View s ctx xs used) (room : 192 ≤ s.stackSp.toNat)
    (h : First s u ctx p st e keys xs used record) :
    let w := second s u ctx p
    View w ctx xs (keys.state :: used) ∧ Effect s w ctx 152 ∧
      Address.Stored w (CollectMarket.buffer s+64) keys.market := by
  have depth := CollectMarket.depth (s := s) (by omega)
  exact CollectArrange.ready _ _ h.view h.effect (by omega) v.lo h.market

theorem absent (view : View s ctx xs used) (room : 192 ≤ s.stackSp.toNat)
    (h : First s u ctx p st e keys xs used record) (ok : Valid e record keys.market)
    (miss : RiskWire.lookup xs keys.risk = none) :
    ∃ y, locate ctx p s = .err 6027 y ∧ Effect s y ctx 192 := by
  obtain ⟨w,fr,_⟩ := setup view room h
  have depth := fr.level
  obtain ⟨t,refuse,post⟩ := missing w (by omega) h.response miss
  unfold second at refuse
  refine ⟨t,?_,chain fr (same post ctx)⟩
  rw [h.step,finish,CollectSequence.bind ((h.validate u).mpr ⟨ok,rfl⟩),
    CollectSequence.bind (CollectArrange.run ..),refused refuse]

structure Located (s y : SvmState) (ctx p : Ptr) (f : Found) (keys : RiskWire.Keys)
    (xs : List Raw) (used : List Key) (record risk : Raw) : Prop where
  op : locate ctx p s = .ok f y
  pid : f.pid = s.readU64 ctx
  domain : f.domain = AccountView.keyPtr (s.readU64 (ctx+8))
  market : Address.Stored y f.market keys.market
  state : BytesAt y f.state record.data
  risk : Image (input y) f.risk risk
  view : View y ctx xs (keys.risk :: keys.state :: used)
  effect : Effect s y ctx 192

theorem locateBoth (view : View s ctx xs used) (room : 192 ≤ s.stackSp.toNat)
    (h : First s u ctx p st e keys xs used record) (ok : Valid e record keys.market)
    (sel : RiskWire.lookup xs keys.risk = some risk) :
    ∃ f y, Located s y ctx p f keys xs used record risk := by
  obtain ⟨w,fr,key⟩ := setup view room h
  have depth := fr.level
  obtain ⟨a,y,hit,im,next,post⟩ := visit w (by omega) h.response sel
  have all := chain fr post
  have valid := (h.validate u).mpr ⟨ok,rfl⟩
  have start := view.lo
  have limit := view.hi
  have base := CollectMarket.depth (s := s) (by omega)
  have top := s.stackSp.toNat_lt
  have pos : (CollectMarket.buffer s+64).toNat = (CollectMarket.buffer s).toNat+64 :=
    u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  have mk := low post key (by omega)
  have reach : Stable u y := fun j ge =>
    (all.above start limit j ge).trans (h.effect.above start limit j ge).symm
  have prev := moved reach h.image
  have recordAt := CollectTable.image prev (by have := next.lo;omega)
  refine ⟨result _ _ _ st a,y,?_,rfl,rfl,mk,recordAt.bytes,im,next,all⟩
  rw [h.step]
  exact last valid hit

end Program.CollectRiskFind
