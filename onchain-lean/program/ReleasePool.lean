import ReleaseQuote

namespace Program.ReleasePool
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage Portfolio OwnerEvents
open CollectTable CollectView CollectShardCheck CollectShardHost CollectProgress FundBuffer
open ReleaseSlot ReleaseQuote

/-! Resolve a positive debt against the actual remaining-account table.
The supplied address service is still a separate runtime premise. -/
structure Input (s : SvmState) (ctx pp row lp : Ptr) (e : Env) (domain : Key) (p : Raw)
    (xs : List Raw) (keys : RiskWire.Keys) (used : List Key) (x : Row) (f : Custody.State) : Prop where
  before : Before s ctx pp row lp p x f 368
  table : View s ctx xs used
  links : Links s ctx (pp+53) e domain x.market
  address : CollectShard.Derived s ctx (pp+53) keys.settlement
  size : ∀ pool, RiskWire.lookup xs keys.settlement = some pool → pool.data.length = 88
  order : ∀ acc pool, GovernInput.Image (input s) acc pool → pool ∈ xs →
    lp.toNat+76 ≤ (AccountView.dataPtr acc).toNat

variable {s t : SvmState} {ctx pp row lp acc seq : Ptr} {p pool : Raw} {x : Row}
    {f : Custody.State} {e : Env} {domain : Key} {xs : List Raw} {keys : RiskWire.Keys}
    {used : List Key}

theorem position (h : Before t ctx pp row lp p x f 264)
    (im : GovernInput.Image (input t) acc pool) (sz : pool.data.length = 88)
    (valid : Valid e pool domain x.market) (order : lp.toNat+76 ≤ (AccountView.dataPtr acc).toNat) :
    CollectLogFrame.Position t ctx (pp+53) row lp (AccountView.dataPtr acc) (view p) 0
      domain p.account.key := by
  have endAt : (AccountView.dataPtr acc).toNat+88 ≤ 2^64 := by rw [← sz];exact im.bytes.fits
  have lo := h.below
  have gap := h.gap
  have low := h.keyLo
  have high := h.keyHi
  have last := h.high
  have size := h.size
  have addr : (pp+53).toNat = pp.toNat+53 := u64_add_ofNat_toNat_noWrap (k := 53) (by omega)
  have off : (AccountView.dataPtr acc+10).toNat = (AccountView.dataPtr acc).toNat+10 :=
    u64_add_ofNat_toNat_noWrap (k := 10) (by omega)
  have dom := AccountImage.asKey im.bytes 10 (by omega)
  rw [valid.2.2.1] at dom
  obtain ⟨src,len⟩ := source h.image (by omega) size
  exact ⟨⟨gap,by omega,by omega,endAt⟩,⟨⟨by rw [asBytes,width];omega,dom⟩,h.owner,src,len,lo,gap,
      by omega,endAt,h.space⟩,low,by omega,by rw [Nat.mul_zero,Nat.add_zero,tail,List.length_drop];omega⟩

structure Selected (s t : SvmState) (ctx pp row lp acc : Ptr) (domain : Key) (p pool : Raw)
    (x : Row) (f : Custody.State) (xs : List Raw) (used : List Key) : Prop where
  image : GovernInput.Image (input t) acc pool
  view : View t ctx xs (pool.account.key :: used)
  effect : Effect s t ctx 104
  hit : Collect.shard ctx (pp+53) s = .ok (AccountView.dataPtr acc) t
  data : Before t ctx pp row lp p x f 264
  pos : CollectLogFrame.Position t ctx (pp+53) row lp (AccountView.dataPtr acc) (ReleaseSlot.view p) 0
    domain p.account.key
  size : pool.data.length = 88
  order : lp.toNat+76 ≤ (AccountView.dataPtr acc).toNat

theorem resolve (h : Input s ctx pp row lp e domain p xs keys used x f)
    (sel : RiskWire.lookup xs keys.settlement = some pool) (yes : Valid e pool domain x.market) :
    ∃ acc t, Selected s t ctx pp row lp acc domain p pool x f xs used := by
  have space := h.before.space
  have sz := h.size pool sel
  obtain ⟨acc,t,im,next,fr,ok⟩ := selected h.table h.links (by omega) h.address sel sz
  obtain ⟨member,key⟩ := RiskWire.lookup_bound sel
  have ord := h.order acc pool (moved (fun j ge => (fr.above h.table.lo h.table.hi j ge).symm) im) member
  have cap := im.bytes.fits
  rw [sz] at cap
  have carried := ReleaseQuote.move h.before fr (by omega)
  exact ⟨acc,t,im,by rw [key];exact next,fr,(ok _ _).mpr ⟨yes,rfl,rfl⟩,carried,
    position carried im sz yes ord,sz,ord⟩

theorem necessary (h : Input s ctx pp row lp e domain p xs keys used x f)
    (op : Collect.applyRow ctx (pp+53) row lp s = .ok () t) :
    ∃ pool seq, RiskWire.lookup xs keys.settlement = some pool ∧
      Valid e pool domain x.market ∧ Fits pool (ReleasePayment.credit x) seq := by
  have space := h.before.space
  have pos : 0 < WideMemory.value s (row+48) := by rw [h.before.quote.due];exact h.before.quote.pos
  rw [CollectCopy.pay pos,bind_ok_iff] at op
  obtain ⟨_,_,credit,_⟩ := op
  have start := credit
  rw [CollectPayment.split,bind_ok_iff] at start
  obtain ⟨a,u,look,_⟩ := start
  obtain ⟨pool,sel,ok⟩ := (decision h.table h.links (by omega) h.address h.size).mp ⟨a,u,look⟩
  obtain ⟨acc,w,found⟩ := resolve h sel ok
  by_cases good : ∃ seq, Fits pool (ReleasePayment.credit x) seq
  · obtain ⟨seq,fit⟩ := good
    exact ⟨pool,seq,sel,ok,fit⟩
  obtain ⟨_,no,_⟩ := CollectCredit.refused found.hit found.pos.layout found.data.quote
    (fun ⟨seq,fit⟩ => good ⟨seq,(compatible found.image found.size).mpr fit⟩)
  rw [no] at credit
  contradiction

end Program.ReleasePool
