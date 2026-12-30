import TickPost

namespace Program.TickBody
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage WideMemory TickCell
open TickPatch TickStore TickDelta TickCounter TickInspect TickPost

/-! The caller may have advanced the generation before entering the
shared code. Capture the page after the arithmetic and the subsequent
stack-only aggregate checks separately. -/
def mutate (a p m atWhole off : Ptr) (count : UInt32) (whole : Ptr)
    (add clear : Bool) (cap : Option Ptr) : SolanaM Unit := do
  applyPage a p m atWhole off count whole add clear
  finish p m whole cap

structure Result (s t : SvmState) (a : Ptr) (i : Nat) (raw : Raw) (d : Venue.Tick.Cell) : Prop where
  out : ∃ u, Writes s u a i raw d ∧ u.stackSp = s.stackSp ∧ GovernInput.Frame u t 112

variable {s t : SvmState} {a m : Ptr} {i : Nat} {raw : Raw} {c d : Venue.Tick.Cell}
    {x : Venue.Tick.Member} {count : UInt32} {whole : Ptr} {add clear : Bool}

theorem checked (plan : Plan s a m i raw c d x count whole add clear)
    (fits : FitsCell d) (units : (whole.toNat : Int) = d.whole) (lim : Limits x)
    (space : 112 ≤ s.stackSp.toNat) (lo : s.stackSp.toNat ≤ m.toNat) (cap : Option Ptr) :
    ∃ t, Result s t a i raw d ∧ ∀ z,
      mutate a (ptr a i) m (wholeAt a i) (UInt64.ofNat i) count whole add clear cap s = .ok () z ↔
        valid d x.q ∧ ceiling cap d.q.natAbs ∧ z = t := by
  obtain ⟨u,write,changes,stack⟩ := written plan
  have sep := plan.sep
  obtain ⟨mask,slot,word,top,off⟩ := plan.layout
  have after : Room u (ptr a i) 112 := ⟨by rw [stack];exact space,by rw [stack];omega,by omega⟩
  obtain ⟨t,fr,test⟩ := TickPost.checked after m whole cap
  have dc := TickPost.decoded changes fits units
  have qty : signLot u m = x.q := by
    have pos : (m+27).toNat = m.toNat+27 := u64_add_ofNat_toNat_noWrap (k := 27) (by omega)
    have limit := lim.size
    have read : value u (m+27) = value s (m+27) := WideMemory.unchanged
      (by unfold Fits;omega) (fun j ge lt => changes.keep j (by unfold outside inSpanNat;omega))
    rw [signLot,read,plan.member.qty,FundSigned.representable _ (by omega)]
  refine ⟨t,⟨u,changes,stack,fr⟩,?_⟩
  intro z
  rw [mutate,CollectSequence.bind write,test,dc,qty]

structure Input (s : SvmState) (a m : Ptr) (i : Nat) (raw : Raw) (x : Venue.Tick.Member) : Prop where
  data : BytesAt s a raw.data
  size : raw.data.length = 4393
  stack : 224 ≤ s.stackSp.toNat
  lo : s.stackSp.toNat ≤ m.toNat
  sep : m.toNat+83 ≤ a.toNat
  off : i < 64
  index : s.readU8 (m+10) = UInt8.ofNat i
  member : TickMemberActive.Fields s m x
  whole : ((s.readU64 (m+75)).toNat : Int) = x.cash/Portfolio.unit
  limits : Limits x

structure AtCell (s : SvmState) (a m : Ptr) (i : Nat) (raw : Raw) (x : Venue.Tick.Member) : Prop where
  data : BytesAt s a raw.data
  size : raw.data.length = 4393
  stack : 112 ≤ s.stackSp.toNat
  lo : s.stackSp.toNat ≤ m.toNat
  sep : m.toNat+83 ≤ a.toNat
  off : i < 64
  index : (s.readU8 (m+10)).toUInt64 = UInt64.ofNat i
  member : TickMemberActive.Fields s m x
  whole : ((s.readU64 (m+75)).toNat : Int) = x.cash/Portfolio.unit
  limits : Limits x

theorem start (h : Input s a m i raw x) :
    ∃ t, GovernInput.Frame s t 112 ∧ AtCell t a m i raw x ∧
      t.readU64 (m+19) = s.readU64 (m+19) ∧
      ∀ p u, Tick.cellAt a m s = .ok p u ↔
        occupied raw i ∧ valid (entry raw i) x.q ∧ p = ptr a i ∧ u = t := by
  have lo := h.lo
  have sep := h.sep
  have top := a.toNat_lt
  have space := h.stack
  have off := h.off
  obtain ⟨t,fr,ok⟩ := TickInspect.selected h.data h.size (by omega) (by omega) off h.index
  have level := fr.level
  have qty : signLot s m = x.q := by
    have bound := h.limits.size
    rw [signLot,h.member.qty,FundSigned.representable _ (by omega)]
  have pos (j : Nat) (small : j ≤ 75) : (m+UInt64.ofNat j).toNat = m.toNat+j :=
    u64_add_ofNat_toNat_noWrap (by omega)
  have field (j : Nat) (small : j ≤ 59) :
      value t (m+UInt64.ofNat j) = value s (m+UInt64.ofNat j) := by
    have eq := pos j (by omega)
    exact WideMemory.unchanged (by unfold Fits;omega) (fun p ge _ => fr.keep p (by omega))
  have word (j : Nat) (small : j ≤ 75) :
      t.readU64 (m+UInt64.ofNat j) = s.readU64 (m+UInt64.ofNat j) := by
    have eq := pos j small
    exact MemBytes.readU64_of_mem_eq (by omega) (fun p ge _ => fr.keep p (by omega))
  have id : t.readU8 (m+10) = s.readU8 (m+10) := by
    have num : (m+10).toNat = _ := pos 10 (by decide)
    exact fr.keep _ (by omega)
  have index : (t.readU8 (m+10)).toUInt64 = UInt64.ofNat i := by
    rw [← UInt64.toNat_inj,id,h.index,UInt8.toNat_toUInt64,UInt8.toNat_ofNat',UInt64.toNat_ofNat',
      Nat.mod_eq_of_lt (by omega : i < 2^8),Nat.mod_eq_of_lt (by omega)]
  have cash : t.readU64 (m+75) = s.readU64 (m+75) := word 75 (by decide)
  exact ⟨t,fr,⟨FundEvent.move h.data (fun j ge _ => fr.keep j (by omega)),h.size,by omega,
    by omega,sep,off,index,⟨(field 27 (by decide)).trans h.member.qty,
      (field 43 (by decide)).trans h.member.weight,(field 59 (by decide)).trans h.member.cash⟩,
    by rw [cash,h.whole],h.limits⟩,word 19 (by decide),by rw [← qty];exact ok⟩

end Program.TickBody
