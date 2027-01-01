import PlacementCrossPrepare

namespace Program.PlacementCrossFinish
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectRows (Book)
open PlacementCrossPrefix (Ready Built)
open PlacementCrossPrepare (Input finish)
open PlaceIndex (market count start)
open PlacementMarketMove (Room slot)
open PlacementMarketInsert (Writes)
open PlacementMarketOrder (Between)
open CollectSequence (bind refused)

variable {b : Book} {s t u v : SvmState} {target margin record listing : Ptr}
    {i n : Nat} {mid : UInt32}

def generation (b : Book) (target : Ptr) : Nat :=
  if target = 16 then 1 else Wire.read b.m.data (start target.toNat+76) 8

structure Index (b : Book) (target : Ptr) (mid : UInt32) (t u : SvmState) (i : Nat) : Prop where
  small : i < 16
  selected : if target = 16 then
      Between b.m mid.toNat (count b.m) i ∧ Writes t u b.p i (count b.m) mid
    else target.toNat = i ∧ t = u
  generationAt : (u.readU64 (slot b.p i+76)).toNat = generation b target
  level : u.stackSp = t.stackSp
  trace : traceOf u = traceOf t
  keep : ∀ j : Ptr, j.toNat < b.p.toNat ∨ b.p.toNat+1698 ≤ j.toNat → u.mem j = t.mem j

theorem inserted (h : Room b.p) (width : count b.m < 16)
    (boundary : Between b.m mid.toNat (count b.m) i) (out : Writes t u b.p i (count b.m) mid) :
    Index b 16 mid t u i := by
  have le := boundary.1
  have a := h.pos i (by omega)
  have c := h.pos (count b.m+1) (by omega)
  have d : (b.p+150).toNat = b.p.toNat+150 :=
    u64_add_ofNat_toNat_noWrap (k:=150) (by have := h.high;omega)
  obtain ⟨x,y,z,moved,row,tail,size⟩ := out.result
  have stored := size.keep (tail.keep row.write.data (.inr (by rw [row.len];omega))) (.inl (by omega))
  have gen : Wire.read (PlacementMarketInit.blank mid) 76 8 = 1 := by
    unfold PlacementMarketInit.blank
    rw [Wire.read_write64 _ _ _ (by
      rw [(Wire.overwrite _ _ _ (by rw [Wire.width,List.length_replicate];decide)).1,List.length_replicate]
      decide)]
    rfl
  refine ⟨by omega,by rw [ite_eq_left rfl];exact ⟨boundary,out⟩,?_,
    size.level.trans (tail.level.trans (row.level.trans moved.stack)),
    size.write.quiet.trans (tail.write.quiet.trans (row.write.quiet.trans moved.trace)),?_⟩
  · exact (read64 stored 76 (by rw [row.len];decide)).trans gen
  · intro j ex
    rw [size.frame j (by unfold inSpanNat;omega),tail.frame j (by unfold inSpanNat;omega),
      row.frame j (by unfold inSpanNat;omega),moved.bytes,ite_eq_right (by omega)]

theorem existing (h : Input b s margin record listing target mid)
    (done : Built b target s (count b.m) t) (present : target ≠ 16) :
    Index b target mid t t target.toNat := by
  have lt : target.toNat < count b.m := by
    rcases h.selected with missing | hit
    · exact (present (UInt64.toNat_inj.mp missing.1)).elim
    · exact hit.1
  have := h.init.cap
  refine ⟨by omega,by rw [ite_eq_right present];exact ⟨rfl,rfl⟩,?_,rfl,rfl,fun _ _ => rfl⟩
  have eq : b.p+UInt64.ofNat (start target.toNat+76) = slot b.p target.toNat+76 := by
    rw [start,UInt64.ofNat_add,UInt64.ofNat_add,UInt64.ofNat_mul,← UInt64.add_assoc,
      ← UInt64.add_assoc];rfl
  have gen := read64 done.current.site.margin (start target.toNat+76)
    (by rw [done.current.site.size];unfold start;omega)
  rw [eq] at gen
  rw [generation,ite_eq_right present]
  exact gen

theorem absent (h : Input b s margin record listing 16 mid) :
    ∀ j, j < count b.m → market b.m j ≠ mid.toNat := by
  rcases h.selected with miss | hit
  · exact miss.2
  · have bad : 16 < count b.m := hit.1
    have := h.init.cap
    omega

theorem full (_h : Input b s margin record listing 16 mid)
    (done : Built b 16 s (count b.m) t) (width : count b.m = 16) :
    finish b.ctx b.p 16 mid t = .err 6011 t := by
  have fail := PlacementMarketOrder.capacity done.current.site.margin done.current.site.size width mid
  rw [finish,ite_eq_left (by decide),refused fail]

def choose (ma target : Ptr) (mid : UInt32) : SolanaM Ptr :=
  if target == 16 then PlacementInsert.insert ma mid else pure target

theorem select (h : Input b s margin record listing target mid)
    (done : Built b target s (count b.m) t) (space : target ≠ 16 ∨ count b.m < 16) :
    ∃ i u, choose b.p target mid t = .ok (UInt64.ofNat i) u ∧ Index b target mid t u i := by
  by_cases missing : target = 16
  · subst target
    have width := space.resolve_left (by simp)
    have order := PlacementCrossPrepare.sorted done.ready h.init.site h.init.cap
    obtain ⟨i,u,boundary,op,writes⟩ := PlacementMarketOrder.insert h.room done.current.site.margin
      done.current.site.size width mid order (absent h)
    exact ⟨i,u,op,inserted h.room width boundary writes⟩
  · refine ⟨target.toNat,t,?_,existing h done missing⟩
    rw [choose,ite_eq_right (mt beq_iff_eq.mp missing),UInt64.ofNat_toNat];rfl

def posted (b : Book) (u : SvmState) (i : Nat) := u.writeU64 (b.ctx+80) (UInt64.ofNat i)

theorem post (h : Input b s margin record listing target mid) (out : Index b target mid t u i)
    (op : choose b.p target mid t = .ok (UInt64.ofNat i) u) :
    finish b.ctx b.p target mid t = .ok (UInt64.ofNat (generation b target)) (posted b u i) := by
  have atI := h.room.pos i (Nat.le_of_lt out.small)
  have low := h.room.low
  have top := h.room.high
  have small := out.small
  have hi := h.init.high
  have a : (b.ctx+80).toNat = b.ctx.toNat+80 := u64_add_ofNat_toNat_noWrap (k:=80) (by omega)
  have c : (slot b.p i+76).toNat = (slot b.p i).toNat+76 :=
    u64_add_ofNat_toNat_noWrap (k:=76) (by omega)
  have gen : (posted b u i).readU64 (slot b.p i+76) = UInt64.ofNat (generation b target) := by
    rw [posted,MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),
      ← out.generationAt,UInt64.ofNat_toNat]
  have read : loadU64 (PlacementInsert.ptr b.p (UInt64.ofNat i)) 76 (posted b u i) =
      .ok (UInt64.ofNat (generation b target)) (posted b u i) := by rw [← gen];rfl
  rw [finish]
  unfold choose at op
  split <;> rename_i test
  · rw [ite_eq_left test] at op
    rw [bind op];exact read
  · rw [ite_eq_right test] at op
    rw [bind op];exact read

end Program.PlacementCrossFinish
