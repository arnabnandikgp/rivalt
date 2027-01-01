import PlacementAliasExitTick
import DepartureEvent
import PlaceMovement

namespace Program.PlacementAliasExit
open LeanSVM LeanSVM.Verify Venue
open CollectSequence (bind)

/-! The tail-completion guard runs after a possible tick removal and its
event. Recover its two input words even for an aliased witness list. -/
variable {s t u : SvmState} {ctx ma r slot next p q : Ptr}

theorem address (ok : inputAddr p 4393 s = .ok q t) :
    t = s ∧ 0x400000000 ≤ q.toNat ∧ q.toNat+4393 ≤ 2^64 := by
  simp only [inputAddr,bind_ok_iff,OwnerContext.one,require_ok_iff,pure_ok_iff] at ok
  obtain ⟨_,⟨lo,rfl⟩,_,⟨hi,rfl⟩,eq,same⟩ := ok
  have low : 0x400000000 ≤ p.toNat := UInt64.le_iff_toNat_le.mp (of_decide_eq_true lo)
  have high : p.toNat ≤ 2^64-1-4393 :=
    UInt64.le_iff_toNat_le.mp (of_decide_eq_true hi)
  rw [eq]
  exact ⟨same,low,by omega⟩

theorem movement (depth : 408 ≤ s.stackSp.toNat)
    (lo : s.stackSp.toNat ≤ ctx.toNat) (hi : ctx.toNat+424 ≤ 0x400000000)
    (record : 0x400000000 ≤ r.toNat) (width : r.toNat+124 ≤ 2^64)
    (ok : PlacementDeparture.movement ctx r next s = .ok () t) :
    ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → j.toNat < 0x400000000 → t.mem j = s.mem j := by
  rw [PlacementDeparture.movement,bind (show loadU8 ctx 240 s = .ok (s.readU8 (ctx+240)) s by rfl)] at ok
  split at ok
  · rw [bind (show loadU64 ctx 416 s = .ok (s.readU64 (ctx+416)) s by rfl),bind_ok_iff] at ok
    obtain ⟨a,v,addr,run⟩ := ok
    obtain ⟨same,above,top⟩ := address addr
    subst v
    obtain ⟨⟨⟩,w,depart,emit⟩ := (bind_ok_iff ..).mp run
    have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k := 240) (by omega)
    obtain ⟨level,keep⟩ := PlacementAliasExitTick.depart (by omega) (by omega) (by omega) top depart
    have src : FundBuffer.Source w r (BankWire.bytes w r 124) := ⟨BankWire.image width,by omega⟩
    have mem : FundBuffer.Source w (ctx+240) (BankWire.bytes w (ctx+240) 75) :=
      ⟨BankWire.image (by omega),by omega⟩
    obtain ⟨z,op,fr⟩ := DepartureEvent.emit src (by rw [BankWire.length];exact Nat.le_refl _) mem
      (BankWire.length ..) (by omega) next
    rw [op] at emit
    cases emit
    exact fun j ge lt => (fr.keep j (by omega)).trans (keep j ge (by omega))
  · have src : FundBuffer.Source s r (BankWire.bytes s r 124) := ⟨BankWire.image width,by omega⟩
    obtain ⟨z,op,fr⟩ := PlaceMovement.emit src (by rw [BankWire.length];exact Nat.le_refl _) (by omega) next
    rw [op] at ok
    cases ok
    exact fun j ge _ => fr.keep j ge

theorem complete (depth : 408 ≤ s.stackSp.toNat)
    (lo : s.stackSp.toNat ≤ ctx.toNat) (hi : ctx.toNat+424 ≤ 0x400000000)
    (record : 0x400000000 ≤ r.toNat) (width : r.toNat+124 ≤ 2^64)
    (ok : PlacementDeparture.finish ctx ma r slot s = .ok () u) :
    PlacementExtras.complete (s.readU64 (ctx+24)) (s.readU64 (ctx+32)) = true := by
  rw [PlacementDeparture.finish,
    bind (show loadU64 r 108 s = .ok (s.readU64 (r+108)) s by rfl),
    bind (show loadU64 ma 101 s = .ok (s.readU64 (ma+101)) s by rfl),
    bind (show loadU64 r 116 s = .ok (s.readU64 (r+116)) s by rfl),bind_ok_iff] at ok
  obtain ⟨⟨⟩,v,guard,run⟩ := ok
  have same := ((require_ok_iff ..).mp guard).2
  subst v
  obtain ⟨⟨⟩,t,move,tail⟩ := (bind_ok_iff ..).mp run
  have keep := movement depth lo hi record width move
  have word (n : Nat) (small : n ≤ 32) :
      loadU64 ctx (UInt64.ofNat n) t = .ok (s.readU64 (ctx+UInt64.ofNat n)) t := by
    have pos : (ctx+UInt64.ofNat n).toNat = ctx.toNat+n := u64_add_ofNat_toNat_noWrap (by omega)
    change SvmStep.ok (t.readU64 (ctx+UInt64.ofNat n)) t = _
    apply congrArg (fun v => SvmStep.ok v t)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => keep j (by omega) (by omega))
  have count : loadU64 ctx 24 t = .ok (s.readU64 (ctx+24)) t := word 24 (by decide)
  have mask : loadU64 ctx 32 t = .ok (s.readU64 (ctx+32)) t := word 32 (by decide)
  rw [bind count,bind mask,bind_ok_iff] at tail
  obtain ⟨⟨⟩,_,counters,_⟩ := tail
  rw [PlaceExit.counters,bind_ok_iff] at counters
  obtain ⟨⟨⟩,_,used,_⟩ := counters
  exact ((require_ok_iff ..).mp used).1

end Program.PlacementAliasExit
