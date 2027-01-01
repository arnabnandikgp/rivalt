import CrossDeficitStorage

namespace Program.CrossDeficitStage
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}
open CrossDeficitPlan (Track fresh first next addMarket)
variable {acc : Track} {ls : List Nat} {space : Nat}
open CrossDeficitVisible (View)
open CrossDeficitInsert (Table)
open CrossDeficitHold (hold gate insert)
open CollectSequence (bind)
variable {s t u : SvmState} {ctx session a r : Ptr}
open CrossDeficitVisible (write)
open CrossDeficitStorage (candidate notify)
open CrossDeficitVector (Written)
variable {p len : Ptr}

theorem later (h : Table s p ls) (room : p.toNat+4*(ls.length+1) < 2^64)
    (same : ∀ j : Ptr, p.toNat ≤ j.toNat → j.toNat < p.toNat+4*(ls.length+1) → t.mem j = s.mem j) :
    Table t p ls := by
  refine ⟨?_,⟨h.vector.low,h.vector.fit,?_⟩,h.low⟩
  · have eq : t.readU32 p = s.readU32 p :=
      MemBytes.readU32_of_mem_eq (by omega) (fun j ge lt => same j ge (by omega))
    rw [eq,h.size]
  · intro i val item
    have lt := (List.getElem?_eq_some_iff.mp item).choose
    have head : (p+4).toNat = p.toNat+4 := u64_add_ofNat_toNat_noWrap (k:=4) (by omega)
    have pos := CrossDeficitVector.addr (p:=p+4) (i:=i) (by omega)
    have eq : t.readU32 (CrossDeficitWords.ptr (p+4) i) =
        s.readU32 (CrossDeficitWords.ptr (p+4) i) :=
      MemBytes.readU32_of_mem_eq (by omega) (fun j ge lt => same j (by omega) (by omega))
    rw [eq,h.vector.word i val item]

structure State (s : SvmState) (ctx session len : Ptr) (acc : Track) (ls : List Nat)
    (xs : List Item) : Prop where
  view : View len.toNat acc ls xs
  table : Table s (dataPtr session+99) ls
  count : (s.readU64 (ctx+144)).toNat = acc.markets.length
  size : s.readU64 (session+ABI.accDataLenOffset) = len
  data : (dataPtr session).toNat = session.toNat+88
  fit : (dataPtr session).toNat+len.toNat < 2^64
  above : ctx.toNat+256 ≤ session.toNat

structure Changed (s t : SvmState) (ctx session : Ptr) (ls : List Nat) : Prop where
  keep : ∀ j : Ptr, (j.toNat < ctx.toNat+144 ∨ ctx.toNat+152 ≤ j.toNat) →
    (j.toNat < (dataPtr session).toNat+99 ∨ (dataPtr session).toNat+103+4*ls.length ≤ j.toNat) →
    t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

theorem staged (h : State s ctx session len acc ls (x::xs))
    (order : ((x::xs).map mid).Pairwise (· < ·)) (valid : CrossDeficitPlan.ready acc x)
    (add : fresh acc x) :
    let out := write len.toNat acc ls x
    ∃ t, candidate ctx session x.leg.market s = .ok () t ∧
      State t ctx session len (next acc x) out xs ∧ Changed s t ctx session out := by
  have := h.fit
  have := h.data
  have := h.above
  have := h.view.fits
  have n : (ctx+144).toNat = ctx.toNat+144 := u64_add_ofNat_toNat_noWrap (k:=144) (by omega)
  have size : (session+ABI.accDataLenOffset).toNat = session.toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k:=80) (by omega)
  have held : (dataPtr session+99).toNat = (dataPtr session).toNat+99 :=
    u64_add_ofNat_toNat_noWrap (k:=99) (by omega)
  let prior := s.readU64 (ctx+144)
  let u := s.writeU64 (ctx+144) (prior+1)
  have small := (valid.2.2 add).2
  have c := FundChunk.word s (ctx+144) (prior+1) (by omega)
  have hlen : u.readU64 (session+ABI.accDataLenOffset) = len :=
    (MemBytes.readU64_of_mem_eq (by omega)
      (fun j ge lt => c.frame j (by unfold inSpanNat;omega))).trans h.size
  have length : AccountView.dataLen session u = .ok len u := by
    simp only [AccountView.dataLen,rawLoadU64,hlen]
  have table : Table u (dataPtr session+99) ls := later h.table (by omega)
    (fun j ge _ => c.frame j (by unfold inSpanNat;omega))
  obtain ⟨t,run,out,frame⟩ := CrossDeficitStorage.stored h.view length h.fit table h.count small add
  have limit : prior.toNat < 16 := h.count ▸ small
  have allow : SolanaM.require (decide (prior < 16)) 6042 s = .ok () s := by
    rw [decide_eq_true (UInt64.lt_iff_toNat_lt.mpr limit)];rfl
  have put : storeU64 ctx 144 (prior+1) s = .ok () u := rfl
  have sz : t.readU64 (session+ABI.accDataLenOffset) = len :=
    (MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => frame.frame j (.inl (by omega)))).trans hlen
  have count : t.readU64 (ctx+144) = prior+1 := by
    have eq : t.readU64 (ctx+144) = u.readU64 (ctx+144) :=
      MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => frame.frame j (.inl (by omega)))
    rw [eq]
    unfold u
    rw [SvmState.readU64_writeU64_same]
  refine ⟨t,?_,⟨CrossDeficitVisible.advance h.view order valid,out,?_,sz,h.data,h.fit,h.above⟩,
    ?_,frame.level.trans c.level,frame.quiet.trans c.write.quiet⟩
  · rw [candidate,bind (RouteRule.wordLoad ..),bind allow,bind put]
    exact run
  · rw [count,UInt64.toNat_add,UInt64.toNat_one,Nat.mod_eq_of_lt (by omega),next,ite_eq_left add]
    exact (congrArg (·+1) h.count).trans CrossDeficitHolds.length.symm
  · intro j outside sep
    exact (frame.frame j (by omega)).trans (c.frame j (by unfold inSpanNat;omega))

end Program.CrossDeficitStage
