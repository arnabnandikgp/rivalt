import PlacementIndividualAliasSearch

namespace Program.PlacementIndividualAliasWindow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PlacementSeekMask (Original)
open PlacementBankTail (count)
variable {s t u v w z : SvmState} {ctx p len q acc slot buf pid n a : Ptr}
    {xs : List SerializedAccSpec} {m d i : Nat}

open PlacementIndividualAliasSearch (derive start)
open CollectView (Effect)
open CollectLookup (mark)

/-- At a cross-portfolio lookup, only these three header words, input
preservation and stack bounds are needed. No uniqueness premise. -/
structure Window (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len ctx : Ptr)
    (m : Nat) : Prop where
  view : PlacementSeekSelect.Context s t p xs len ctx m
  lo : t.stackSp.toNat ≤ ctx.toNat
  hi : ctx.toNat+256 ≤ s.stackSp.toNat

theorem effect (h : Window s t p xs len ctx m) (fr : Effect t u ctx d)
    (bits : Original xs (u.readU64 (ctx+32))) : Window s u p xs len ctx (m+d) := by
  have top := s.stackSp.toNat_lt
  have lo := h.lo
  have hi := h.hi
  have slow := h.view.frame.level
  have next := fr.level
  have a : (ctx+24).toNat = ctx.toNat+24 := u64_add_ofNat_toNat_noWrap (k:=24) (by omega)
  have b : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k:=152) (by omega)
  have size : u.readU64 (ctx+24) = t.readU64 (ctx+24) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => fr.keep j (by omega) (.inl (by omega)))
  have first : u.readU64 (ctx+152) = t.readU64 (ctx+152) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => fr.keep j (by omega) (.inr (by omega)))
  refine ⟨⟨h.view.bank,⟨by omega,?_,fr.trace.trans h.view.frame.trace⟩,h.view.many,h.view.cap,
    size.trans h.view.size,first.trans h.view.start,h.view.below,bits⟩,by omega,hi⟩
  intro j ge
  exact (fr.keep j (by omega) (.inr (by omega))).trans (h.view.frame.keep j ge)

theorem advance (h : Window s t p xs len ctx m) (fr : GovernInput.Frame t u d) :
    Window s u p xs len ctx (m+d) := by
  have lo := h.lo
  have hi := h.hi
  have top := s.stackSp.toNat_lt
  have a : (ctx+32).toNat = ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  have same : u.readU64 (ctx+32) = t.readU64 (ctx+32) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => fr.keep j (by omega))
  exact effect h (CollectView.same fr _) (by rw [same];exact h.view.prior)

theorem selected {k : Key} (h : Window s t p xs len ctx m) (key : AccountImage.KeyAt t q k)
    (ok : CollectLookup.select ctx q t = .ok acc u) :
    Effect t u ctx 0 ∧ Original xs (u.readU64 (ctx+32)) := by
  obtain ⟨⟨j,_,_,rfl⟩,bits⟩ := PlacementSeekSelect.risk h.view key ok
  have hi := h.hi
  have top := s.stackSp.toNat_lt
  have a : (ctx+32).toNat = ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  refine ⟨⟨rfl,?_,rfl⟩,bits⟩
  intro j _ skip
  exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)

theorem bounds (ok : CollectLookup.select ctx q t = .ok acc u) :
    0x400000000 ≤ acc.toNat ∧ acc.toNat+331 < 2^64 := by
  unfold CollectLookup.select at ok
  iterate 7
    rw [bind_ok_iff] at ok
    obtain ⟨_,_,_,ok⟩ := ok
  simp only [inputAddr,bind_ok_iff,OwnerContext.one,require_ok_iff,pure_ok_iff] at ok
  obtain ⟨_,⟨lo,rfl⟩,_,⟨hi,rfl⟩,eq,_⟩ := ok
  rw [eq]
  have high := UInt64.le_iff_toNat_le.mp (of_decide_eq_true hi)
  change _ ≤ 2^64-1-331 at high
  exact ⟨UInt64.le_iff_toNat_le.mp (of_decide_eq_true lo),by omega⟩

theorem lookup (h : Window s t p xs len ctx m) (room : 40 ≤ t.stackSp.toNat)
    (ok : Collect.lookup ctx buf n t = .ok acc u) :
    Effect t u ctx 40 ∧ Original xs (u.readU64 (ctx+32)) ∧
    0x400000000 ≤ acc.toNat ∧ acc.toNat+331 < 2^64 := by
  rw [CollectLookup.split,bind_ok_iff] at ok
  obtain ⟨q,v,op,hit⟩ := ok
  obtain ⟨fr,k,key⟩ := derive room op
  obtain ⟨mark,bits⟩ := selected (advance h fr) key hit
  exact ⟨CollectView.chain (CollectView.same fr _) mark,bits,bounds hit⟩

end Program.PlacementIndividualAliasWindow
