import CollectSequence

namespace Program.CollectState
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath
open CollectSequence

/-! The first account lookup must select the market's state record.
Its domain-independent key must match the earlier market response. -/
variable {s t u v y : SvmState} {ctx p b d pid st a r : Ptr} {f : Found}
    {xs : List Raw} {used : List Key} {keys : RiskWire.Keys}
variable {k : Key} {n : Nat} {record : Raw} {e : Env}

theorem high (view : View s ctx xs used) (fr : Effect s t ctx n)
    (key : Address.Stored (input s) p k) : Address.Stored t p k := by
  have lo := view.lo
  have hi := view.hi
  have lev := fr.level
  have pos : 0x400000000 ≤ p.toNat := key.above
  exact ⟨by omega,FundEvent.move key.bytes (fun j ge _ => fr.above lo hi j (by omega))⟩

theorem low (fr : Effect s t ctx n) (stored : Address.Stored s p k)
    (limit : p.toNat+32 ≤ ctx.toNat) : Address.Stored t p k := by
  have lev := fr.level
  have above := stored.above
  refine ⟨by omega,FundEvent.move stored.bytes ?_⟩
  intro j ge lt
  rw [width] at lt
  exact fr.keep j (by omega) (.inl (by omega))

structure First (s u : SvmState) (ctx p st : Ptr) (e : Env) (keys : RiskWire.Keys)
    (xs : List Raw) (used : List Key) (record : Raw) : Prop where
  step : locate ctx p s =
    finish ctx p (s.readU64 ctx) (s.readU64 (ctx+8)) (CollectMarket.buffer s) st u
  validate : ∀ y, state st (s.readU64 ctx) (CollectMarket.buffer s) u = .ok () y ↔
    Valid e record keys.market ∧ y = u
  response : Agrees (CollectArrange.args u p (s.readU64 (ctx+8)) (CollectMarket.buffer s))
    ctx (CollectMarket.buffer s) 3 keys.risk
  image : Image (input u) st record
  view : View u ctx xs (keys.state :: used)
  market : Address.Stored u (CollectMarket.buffer s+64) keys.market
  effect : Effect s u ctx 152

theorem fetch (view : View s ctx xs used) (addr : Addresses s ctx p keys)
    (room : 152 ≤ s.stackSp.toNat)
    (id : Address.Stored (input s) (s.readU64 ctx) e.runtime.clearing)
    (sel : RiskWire.lookup xs keys.state = some record) (sz : record.data.length = 51) :
    ∃ st u, First s u ctx p st e keys xs used record := by
  obtain ⟨t,op,fr,mk⟩ := CollectMarket.returned (by omega) addr.market
  have dep := fr.level
  have v := CollectView.advance view fr
  obtain ⟨st,u,hit,im,next,eff⟩ := visit v (by omega) (addr.stateKey t op) sel
  have all := chain (same fr ctx) eff
  have lo := view.lo
  have hi := view.hi
  have top := s.stackSp.toNat_lt
  have level := all.level
  have depth := CollectMarket.depth (s := s) (by omega)
  have pos : (CollectMarket.buffer s+64).toNat = (CollectMarket.buffer s).toNat+64 :=
    u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  have market := low eff mk (by omega)
  have h := CollectPath.checked (e := e) (CollectTable.image im (by omega))
    (high view all id) market sz
  exact ⟨st,u,stages op hit,h,addr.riskKey t st u op hit,im,next,market,all⟩

theorem valid (h : First s u ctx p st e keys xs used record)
    (ok : locate ctx p s = .ok f y) : Valid e record keys.market := by
  rw [h.step] at ok
  obtain ⟨z,op⟩ := necessary ok
  exact ((h.validate z).mp op).1

end Program.CollectState
