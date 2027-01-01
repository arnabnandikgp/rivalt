import PlacementCrossFinish

namespace Program.PlacementCrossResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectRows (Book)
open PlacementCrossPrefix (Ready Built rows used flag spent)
open PlacementCrossPrepare (Input finish width)
open PlacementCrossFinish (Index generation posted)
open PlacementCrossWalk (walk)
open PlaceIndex (count)
open CollectSequence (bind)
variable {b : Book} {s t u v : SvmState} {target margin record listing gen : Ptr}
    {i : Nat} {mid : UInt32}

structure Output (b : Book) (s v : SvmState) (target : Ptr) (mid : UInt32) (i : Nat) : Prop where
  history : ∃ t u, Built b target s (count b.m) t ∧ Index b target mid t u i ∧ v = posted b u i
  selected : v.readU64 (b.ctx+80) = UInt64.ofNat i
  small : i < 16
  tracked : CollectMask.Tracked (v.readU64 (b.ctx+32)) b.xs (used b target (count b.m))
  totals : PlacementAppend.Balance v (b.ctx+160) (rows b target (count b.m))
  restricted : (v.readU64 (b.ctx+16) != 0) = flag b target (count b.m)
  level : v.stackSp.toNat + spent b target (count b.m) = s.stackSp.toNat
  trace : traceOf v = traceOf s
  keep : ∀ j : Ptr, b.ctx.toNat+256 ≤ j.toNat →
    (j.toNat < b.p.toNat ∨ b.p.toNat+1698 ≤ j.toNat) → v.mem j = s.mem j

theorem result (h : Input b s margin record listing target mid)
    (done : Built b target s (count b.m) t) (out : Index b target mid t u i) :
    Output b s (posted b u i) target mid i := by
  have hi := h.init.high
  have lo := h.init.site.view.lo
  have low := h.room.low
  have a : (b.ctx+80).toNat = b.ctx.toNat+80 := u64_add_ofNat_toNat_noWrap (k:=80) (by omega)
  have same (j : Ptr) (ex : j.toNat < b.ctx.toNat+80 ∨ b.ctx.toNat+88 ≤ j.toNat)
      (gap : j.toNat < b.p.toNat ∨ b.p.toNat+1698 ≤ j.toNat) :
      (posted b u i).mem j = t.mem j :=
    (MemBytes.writeU64_mem_outside u (b.ctx+80) j (UInt64.ofNat i) (by omega) (by omega)).trans
      (out.keep j gap)
  have word (off : Ptr) (ok : off.toNat ≤ 32) :
      (posted b u i).readU64 (b.ctx+off) = t.readU64 (b.ctx+off) := by
    have pos : (b.ctx+off).toNat = b.ctx.toNat+off.toNat := u64_add_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j _ lt => same j (by omega) (by omega))
  have p := PlacementCrossFrame.pos hi
  have q : (b.ctx+160+48).toNat = b.ctx.toNat+208 := by
    rw [u64_add_toNat_noWrap (by change (b.ctx+160).toNat+48 < 2^64;omega),p];rfl
  refine ⟨⟨t,u,done,out,rfl⟩,SvmState.readU64_writeU64_same ..,out.small,?_,⟨?_,?_⟩,?_,
    ?_,out.trace.trans done.frame.trace,?_⟩
  · rw [word 32 (by decide)];exact done.current.site.view.tracked
  · exact (WideMemory.unchanged (by unfold WideMemory.Fits;omega)
      (fun j ge lt => same j (by omega) (by omega))).trans done.current.sums.weighted
  · exact (WideMemory.unchanged (by unfold WideMemory.Fits;omega)
      (fun j ge lt => same j (by omega) (by omega))).trans done.current.sums.debit
  · rw [word 16 (by decide)];exact done.current.restricted
  · change u.stackSp.toNat + _ = _
    rw [out.level];exact done.frame.level
  · intro j ge gap
    exact (same j (by omega) gap).trans (done.frame.keep j (by omega) (by omega) (by omega) (by omega))

def Allowed (b : Book) (target : Ptr) :=
  Ready b target (count b.m) ∧ (target ≠ 16 ∨ count b.m < 16)

theorem checked (h : Input b s margin record listing target mid) :
    FundSpec.Spec s (walk b.ctx b.p target (width s b))
      (Ready b target (count b.m)) (Built b target s (count b.m)) := by
  have sz := PlacementCrossPrepare.size h
  have op := PlacementCrossWalk.checked (b:=b) (target:=target) (base:=s) (count:=width s b)
    (by rw [sz];exact h.init)
  rwa [sz] at op

theorem complete (h : Input b s margin record listing target mid) (ok : Allowed b target) :
    ∃ v, PlacementMarkets.prepare b.ctx b.p margin record listing s =
      .ok (UInt64.ofNat (generation b target)) v ∧ ∃ i, Output b s v target mid i := by
  obtain ⟨t,op⟩ := (checked h).complete ok.1
  have done := ((checked h).committed op).2
  obtain ⟨i,u,selected,out⟩ := PlacementCrossFinish.select h done ok.2
  refine ⟨_,?_,i,result h done out⟩
  rw [PlacementCrossPrepare.split h,bind op]
  exact PlacementCrossFinish.post h out selected

theorem capacity (h : Input b s margin record listing 16 mid)
    (ok : Ready b 16 (count b.m)) (full : count b.m = 16) :
    ∃ t, PlacementMarkets.prepare b.ctx b.p margin record listing s = .err 6011 t ∧
      Built b 16 s (count b.m) t := by
  obtain ⟨t,op⟩ := (checked h).complete ok
  have done := ((checked h).committed op).2
  refine ⟨t,?_,done⟩
  rw [PlacementCrossPrepare.split h,bind op]
  exact PlacementCrossFinish.full h done full

theorem committed (h : Input b s margin record listing target mid)
    (pass : PlacementMarkets.prepare b.ctx b.p margin record listing s = .ok gen v) :
    Allowed b target ∧ gen.toNat = generation b target ∧ ∃ i, Output b s v target mid i := by
  have run := pass
  rw [PlacementCrossPrepare.split h,bind_ok_iff,OwnerContext.one] at run
  obtain ⟨t,op,tail⟩ := run
  obtain ⟨ready,done⟩ := (checked h).committed op
  have space : target ≠ 16 ∨ count b.m < 16 := by
    by_cases selected : target = 16
    · subst target
      by_cases full : count b.m = 16
      · rw [PlacementCrossFinish.full h done full] at tail
        contradiction
      · exact .inr (by have := h.init.cap;omega)
    · exact .inl selected
  obtain ⟨i,u,selected,out⟩ := PlacementCrossFinish.select h done space
  rw [PlacementCrossFinish.post h out selected] at tail
  cases tail
  refine ⟨⟨ready,space⟩,?_,i,result h done out⟩
  rw [← out.generationAt,UInt64.ofNat_toNat]

end Program.PlacementCrossResult
