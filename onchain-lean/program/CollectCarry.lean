import CollectShardHost
import CollectApply

namespace Program.CollectCarry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput CollectTable CollectView CollectVisit Portfolio CollectShardCheck CollectCharge CollectDistribution
open CollectApply CollectLogFrame CollectProgress CollectSerialized WideMemory FundBuffer

/-! Carry only pre-lookup images. A successful search uses scratch
below them and can change just the used-key word in the context. -/
structure Before (s : SvmState) (ctx a r l : Ptr) (m : Raw) (i : Nat)
    (account : Key) (x : Row) (total prior : Nat) (f : Custody.State) : Prop where
  below : s.stackSp.toNat ≤ ctx.toNat
  gap : ctx.toNat+160 ≤ r.toNat
  margin : Margin s a r l m
  owner : Source s (s.readU64 (ctx+16)) (asBytes account)
  keyLo : r.toNat+80 ≤ (s.readU64 (ctx+16)).toNat
  keyHi : (s.readU64 (ctx+16)).toNat+32 ≤ a.toNat
  bound : 154+96*i+76 ≤ m.data.length
  cell : SlotData s r x
  quote : CollectQuote.Inputs s ctx r l total prior (due x).toNat f
  space : 368 ≤ s.stackSp.toNat

variable {s t : SvmState} {ctx a r l acc : Ptr} {m pool : Raw} {i : Nat} {e : Env}
    {domain account : Key} {x : Row} {total prior : Nat} {f : Custody.State}

theorem move (h : Before s ctx a r l m i account x total prior f) (fr : Effect s t ctx 104)
    (fit : l.toNat+68 ≤ 2^64) :
    Margin t a r l m ∧ SlotData t r x ∧ CollectQuote.Inputs t ctx r l total prior (due x).toNat f ∧
      t.readU64 (ctx+16) = s.readU64 (ctx+16) := by
  have lo := h.below
  have gap := h.gap
  have start := h.margin.low
  have stop := h.margin.high
  have same (j : Ptr) (ge : ctx.toNat+40 ≤ j.toNat) : t.mem j = s.mem j :=
    fr.keep j (by omega) (by omega)
  have wide (j : Ptr) (ge : ctx.toNat+40 ≤ j.toNat) (endPos : j.toNat+16 ≤ 2^64) :
      value t j = value s j :=
    WideMemory.unchanged endPos (fun k g _ => same k (by omega))
  have plus (j : Ptr) (n : Nat) (ge : ctx.toNat+40 ≤ j.toNat+n) (endPos : j.toNat+n+16 ≤ 2^64) :
      value t (j+UInt64.ofNat n) = value s (j+UInt64.ofNat n) := by
    have pos : (j+UInt64.ofNat n).toNat = j.toNat+n := u64_add_ofNat_toNat_noWrap (by omega)
    exact wide _ (by omega) (by omega)
  have word (j : Ptr) (n : Nat) (ge : ctx.toNat+40 ≤ j.toNat+n) (endPos : j.toNat+n+8 ≤ 2^64) :
      t.readU64 (j+UInt64.ofNat n) = s.readU64 (j+UInt64.ofNat n) := by
    have pos : (j+UInt64.ofNat n).toNat = j.toNat+n := u64_add_ofNat_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun k g _ => same k (by omega))
  have ptr : (ctx+16).toNat = ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have d := h.cell
  have q := h.quote
  have w : t.readU64 (l+44) = s.readU64 (l+44) := word l 44 (by omega) (by omega)
  have v : t.readU64 (l+60) = s.readU64 (l+60) := word l 60 (by omega) (by omega)
  have b : t.readU64 (ctx+144) = s.readU64 (ctx+144) := word ctx 144 (by omega) (by omega)
  have debt := plus r 48 (by omega) (by omega)
  exact ⟨⟨CollectLogFrame.transport h.margin.image (fun j ge _ => same j (by omega)),start,stop⟩,
    ⟨(wide r (by omega) (by omega)).trans d.checkpoint,(plus r 16 (by omega) (by omega)).trans d.trade,
      (plus r 32 (by omega) (by omega)).trans d.funding,debt.trans d.debt⟩,
    ⟨debt.trans q.due,(plus ctx 80 (by omega) (by omega)).trans q.sum,
      ⟨(plus ctx 128 (by omega) (by omega)).trans q.prev.ticks,by rw [b,q.prev.charged]⟩,
      ⟨by rw [w,q.alloc.active],(word l 52 (by omega) (by omega)).trans q.alloc.fees,
        by rw [v,q.alloc.settlement]⟩,q.backed,q.cash,q.bounds,q.pos⟩,
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => fr.keep j (by omega) (by omega))⟩

theorem position (h : Before s ctx a r l m i account x total prior f) (fr : Effect s t ctx 104)
    (im : Image (input t) acc pool) (sz : pool.data.length = 88)
    (valid : Valid e pool domain x.market) (ordered : l.toNat+68 ≤ (AccountView.dataPtr acc).toNat) :
    Position t ctx (slot a i) r l (AccountView.dataPtr acc) m i domain account := by
  have fit : (AccountView.dataPtr acc).toNat+88 ≤ 2^64 := by
    rw [← sz];exact im.bytes.fits
  obtain ⟨margin,_,_,ptr⟩ := move h fr (by omega)
  have len := h.bound
  have top := h.space
  have lo := h.below
  have gap := h.gap
  have start := h.margin.low
  have stop := h.margin.high
  have lev := fr.level
  have pos : (slot a i).toNat = a.toNat+(154+96*i) := u64_add_ofNat_toNat_noWrap (by omega)
  have off : (AccountView.dataPtr acc+10).toNat = (AccountView.dataPtr acc).toNat+10 :=
    u64_add_ofNat_toNat_noWrap (k := 10) (by omega)
  have dom := AccountImage.asKey im.bytes 10 (by omega)
  rw [valid.2.2.1] at dom
  have own := h.owner
  have base := h.keyLo
  have endKey := h.keyHi
  refine ⟨⟨gap,by omega,ordered,fit⟩,
    ⟨⟨by rw [asBytes,width];omega,dom⟩,?_,?_,len,by omega,gap,by omega,fit,by omega⟩,
    by rw [ptr];exact base,by rw [ptr];omega,by rw [List.length_drop];omega⟩
  · rw [ptr]
    refine ⟨CollectLogFrame.transport own.image ?_,by omega⟩
    intro j ge _
    exact fr.keep j (by omega) (by omega)
  · refine ⟨⟨by rw [List.length_drop];omega,?_⟩,by omega⟩
    intro j hj
    unfold slot
    rw [UInt64.add_assoc,← UInt64.ofNat_add,margin.image.data _ (by rw [List.length_drop] at hj;omega),
      List.getElem_drop]

end Program.CollectCarry
